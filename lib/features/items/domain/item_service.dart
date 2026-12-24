import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../database/app_database.dart';
import 'item_draft.dart';
import 'item_time.dart';
import 'recurrence.dart';

/// Takes back one change.
typedef Undo = Future<void> Function();

/// The only place that changes items.
///
/// Every method saves in one transaction and then calls [onChanged], which
/// brings the alerts on the phone in line. No screen has to remember that.
class ItemService {
  ItemService(
    this._db, {
    required Future<void> Function(Set<String> closed) onChanged,
    int Function()? standardReminder,
    DateTime Function() now = DateTime.now,
  })  : _onChanged = onChanged,
        _standardReminder = standardReminder,
        _now = now;

  final AppDatabase _db;

  /// Gets the items that no longer need a notification on screen.
  final Future<void> Function(Set<String> closed) _onChanged;

  /// Minutes before the time, for new items that do not say when to remind.
  final int Function()? _standardReminder;
  final DateTime Function() _now;

  static const Duration keepDeleted = Duration(days: 30);

  // ── Create ────────────────────────────────────────────────────────────────

  Future<Item> create(ItemDraft draft) async {
    if (draft.reminders == null && draft.type != ItemType.alarm) {
      draft = draft.copyWith(reminders: {_standardReminder?.call() ?? 0});
    }
    final id = const Uuid().v4();
    final nowMs = _now().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await _db.into(_db.items).insert(
            _fields(draft).copyWith(
              id: Value(id),
              parentId: Value(draft.parentId),
              aiTranscript: Value(draft.transcript),
              createdAt: Value(nowMs),
              updatedAt: Value(nowMs),
            ),
          );
      await _setReminders(id, draft.effectiveReminders);
    });
    await _changed();
    return (await _db.itemDao.getById(id))!;
  }

  Future<void> undoCreate(String id) async {
    final ids = await _withSubtasks(id);
    await (_db.delete(_db.items)..where((t) => t.id.isIn(ids))).go();
    await _changed(ids);
  }

  Future<Item> duplicate(String id) async {
    final copyId = await _db.transaction(() async {
      final item = await _get(id);
      final copyId = await _copy(item, title: '${item.title} (copy)');
      for (final step in await _db.itemDao.subtasks(id).get()) {
        await _copy(step, title: step.title, parentId: copyId);
      }
      return copyId;
    });
    await _changed();
    return _get(copyId);
  }

  Future<String> _copy(
    Item item, {
    required String title,
    String? parentId,
  }) async {
    final id = const Uuid().v4();
    final nowMs = _now().millisecondsSinceEpoch;
    await _db.into(_db.items).insert(item.copyWith(
          id: id,
          title: title,
          parentId: Value(parentId ?? item.parentId),
          status: 'pending',
          snoozedUntil: const Value(null),
          createdAt: nowMs,
          updatedAt: nowMs,
        ));
    await _setReminders(
        id, (await _db.itemDao.reminderMinutes(item.id).get()).toSet());
    return id;
  }

  // ── Change ────────────────────────────────────────────────────────────────

  Future<void> edit(String id, ItemDraft draft) async {
    await _db.transaction(() async {
      final before = await _get(id);
      final moved = before.storedTime != draft.time;
      await _write(
        id,
        _fields(draft).copyWith(
          snoozedUntil: moved ? const Value(null) : const Value.absent(),
          // A finished alarm that gets a new time should ring.
          status: draft.type == ItemType.alarm && moved
              ? const Value('pending')
              : const Value.absent(),
        ),
      );
      await _setReminders(id, draft.effectiveReminders);
    });
    await _changed({id});
  }

  /// Saves a new title and text, without touching the rest.
  Future<void> editText(String id, {String? title, String? notes}) => _write(
        id,
        ItemsCompanion(
          title: title == null ? const Value.absent() : Value(title.trim()),
          notes: notes == null ? const Value.absent() : Value(_clean(notes)),
        ),
      ).then((_) => _changed());

  Future<Undo> reschedule(String id, DateTime time) =>
      _undoable([id], () async {
        final item = await _get(id);
        await _write(id, _movedTo(item, time));
        if (item.storedTime == null) await _setReminders(id, const {0});
      });

  /// Moves an item to another day and keeps its time of day.
  Future<Undo> moveToDay(String id, DateTime day) async {
    final item = await _get(id);
    final time = item.storedTime;
    if (time == null) {
      final draft = ItemDraft.of(item, reminders: const {0})
          .copyWith(time: endOfDay(day), allDay: true);
      return _undoable([id], () async {
        await _write(id, _fields(draft));
        await _setReminders(id, draft.effectiveReminders);
      });
    }
    return reschedule(
        id, DateTime(day.year, day.month, day.day, time.hour, time.minute));
  }

  /// Moves tasks to today. A time of day that has passed is dropped, or the
  /// task would be late again at once.
  Future<Undo> moveOverdueToToday(List<String> ids) => _undoable(ids, () async {
        final now = _now();
        for (final id in ids) {
          final item = await _get(id);
          final old = item.storedTime ?? endOfDay(now);
          final time =
              DateTime(now.year, now.month, now.day, old.hour, old.minute);
          final isAhead = time.isAfter(now);
          await _write(
            id,
            _movedTo(item, isAhead ? time : endOfDay(now)).copyWith(
                isAllDay: isAhead ? const Value.absent() : const Value(true)),
          );
        }
      });

  Future<Undo> moveToWorkspace(String id, String? workspaceId) async {
    return moveAllToWorkspace(await _withSubtasks(id), workspaceId);
  }

  Future<Undo> moveAllToWorkspace(List<String> ids, String? workspaceId) =>
      _undoable(ids, () async {
        for (final id in ids) {
          await _write(id, ItemsCompanion(workspaceId: Value(workspaceId)));
        }
      });

  /// One extra reminder. Everything else about the item stays.
  Future<void> snooze(String id, DateTime until) async {
    await _write(
        id, ItemsCompanion(snoozedUntil: Value(until.millisecondsSinceEpoch)));
    await _changed();
  }

  /// Switches an alarm on or off. A one-time alarm that has rung gets the next
  /// day on which its time is still ahead.
  Future<void> setAlarmOn(String id, {required bool on}) async {
    final item = await _get(id);
    final time = item.storedTime;
    await _write(
      id,
      ItemsCompanion(
        status: Value(on ? 'pending' : 'completed'),
        snoozedUntil: const Value(null),
        fireAt: on && time != null && item.recurrence == null
            ? Value(_nextTime(time).millisecondsSinceEpoch)
            : const Value.absent(),
      ),
    );
    await _changed({id});
  }

  // ── Complete and reopen ───────────────────────────────────────────────────

  /// Completes an item. A repeating item completes one [occurrence], by
  /// default the current one, and moves on to the next.
  Future<Undo> complete(String id, {DateTime? occurrence}) =>
      _finish(id, occurrence: occurrence, done: true);

  /// Moves a repeating item on to its next occurrence without completing it.
  Future<Undo> skip(String id) => _finish(id, done: false);

  Future<Undo> _finish(
    String id, {
    DateTime? occurrence,
    required bool done,
  }) async {
    final ids = await _withSubtasks(id);
    return _undoable(ids, () async {
      final item = await _get(id);
      final rule = item.recurrence;
      final first = item.storedTime;
      if (rule == null || first == null || item.type == ItemType.alarm) {
        for (final each in ids) {
          await _write(
              each,
              const ItemsCompanion(
                  status: Value('completed'), snoozedUntil: Value(null)));
        }
        return;
      }

      final due = occurrence ?? item.timeAt(_now())!;
      // That day was already done, for example from another notification.
      if (dayOf(first).isAfter(dayOf(due))) return;
      final next = rule.firstFrom(DateTime(due.year, due.month, due.day + 1),
          time: first);
      await _write(id, _movedTo(item, next));
      for (final step in ids.skip(1)) {
        await _write(step, const ItemsCompanion(status: Value('pending')));
      }
      if (done) await _logDone(id, due);
    });
  }

  /// Opens an item again. For a repeating item, [day] is the day to open.
  Future<Undo> reopen(String id, {DateTime? day}) => _undoable([id], () async {
        final item = await _get(id);
        final time = item.storedTime;
        if (item.recurrence == null || day == null || time == null) {
          await _write(id, const ItemsCompanion(status: Value('pending')));
          return;
        }
        await (_db.delete(_db.dailyLogs)
              ..where((l) => l.id.equals('${id}_${dayNumber(day)}')))
            .go();
        await _write(
          id,
          _movedTo(item,
              DateTime(day.year, day.month, day.day, time.hour, time.minute)),
        );
      });

  Future<void> _logDone(String id, DateTime day) {
    final nowMs = _now().millisecondsSinceEpoch;
    return _db.into(_db.dailyLogs).insertOnConflictUpdate(
          DailyLogsCompanion.insert(
            id: '${id}_${dayNumber(day)}',
            itemId: id,
            logDate: dayNumber(day),
            status: 'completed',
            doneAt: Value(nowMs),
            createdAt: nowMs,
          ),
        );
  }

  // ── Delete ────────────────────────────────────────────────────────────────

  /// Hides an item with its subtasks. It is removed for good after
  /// [keepDeleted].
  Future<Undo> delete(String id) => deleteAll([id]);

  Future<Undo> deleteAll(Iterable<String> ids) async {
    final all = [for (final id in ids) ...await _withSubtasks(id)];
    final nowMs = _now().millisecondsSinceEpoch;
    return _undoable(all, () async {
      await (_db.update(_db.items)..where((t) => t.id.isIn(all)))
          .write(ItemsCompanion(deletedAt: Value(nowMs)));
    });
  }

  /// Removes what was deleted more than [keepDeleted] ago.
  Future<void> purgeDeleted() async {
    final limit = _now().subtract(keepDeleted).millisecondsSinceEpoch;
    await (_db.delete(_db.items)
          ..where((t) => t.deletedAt.isSmallerThanValue(limit)))
        .go();
    // Items of a workspace go first, because they point to it.
    await (_db.delete(_db.workspaces)
          ..where((w) =>
              w.deletedAt.isSmallerThanValue(limit) &
              notExistsQuery(_db.select(_db.items)
                ..where((t) => t.workspaceId.equalsExp(w.id)))))
        .go();
  }

  // ── Shared parts ──────────────────────────────────────────────────────────

  Future<Item> _get(String id) async =>
      await _db.itemDao.getById(id) ??
      (throw StateError('This item no longer exists.'));

  Future<List<String>> _withSubtasks(String id) async => [
        id,
        for (final step in await _db.itemDao.subtasks(id).get()) step.id,
      ];

  /// Runs [change] on the items [ids] and returns how to take it back.
  Future<Undo> _undoable(
    List<String> ids,
    Future<void> Function() change,
  ) async {
    late final List<Item> items;
    late final List<ItemReminder> reminders;
    late final List<DailyLog> logs;
    await _db.transaction(() async {
      items = await (_db.select(_db.items)..where((t) => t.id.isIn(ids))).get();
      reminders = await (_db.select(_db.itemReminders)
            ..where((r) => r.itemId.isIn(ids)))
          .get();
      logs = await (_db.select(_db.dailyLogs)..where((l) => l.itemId.isIn(ids)))
          .get();
      await change();
    });
    await _changed(ids);
    return () async {
      await _db.transaction(() async {
        for (final item in items) {
          // With false, empty fields are restored as well.
          await _db
              .into(_db.items)
              .insertOnConflictUpdate(item.toCompanion(false));
        }
        await (_db.delete(_db.itemReminders)..where((r) => r.itemId.isIn(ids)))
            .go();
        await (_db.delete(_db.dailyLogs)..where((l) => l.itemId.isIn(ids)))
            .go();
        await _db.batch((b) => b
          ..insertAll(_db.itemReminders, reminders)
          ..insertAll(_db.dailyLogs, logs));
      });
      await _changed();
    };
  }

  Future<void> _write(String id, ItemsCompanion changes) =>
      (_db.update(_db.items)..where((t) => t.id.equals(id))).write(
          changes.copyWith(updatedAt: Value(_now().millisecondsSinceEpoch)));

  Future<void> _setReminders(String id, Set<int> minutes) async {
    await (_db.delete(_db.itemReminders)..where((r) => r.itemId.equals(id)))
        .go();
    await _db.batch((b) => b.insertAll(_db.itemReminders, [
          for (final m in minutes)
            ItemRemindersCompanion.insert(itemId: id, minutesBefore: m),
        ]));
  }

  Future<void> _changed([Iterable<String> closed = const []]) async {
    try {
      await _onChanged(closed.toSet());
    } catch (e, stack) {
      // The item is saved. The next sync tries again.
      debugPrint('Alerts could not be updated: $e\n$stack');
    }
  }

  /// The columns for [draft]. Each type keeps its time in one column.
  ItemsCompanion _fields(ItemDraft draft) {
    var time = draft.time;
    final rule = time == null ? null : draft.recurrence;
    if (time != null && draft.allDay) time = endOfDay(time);
    if (time != null && rule != null) {
      time = rule.firstFrom(dayOf(time), time: time);
    } else if (time != null && draft.type == ItemType.alarm) {
      time = _nextTime(time);
    }
    final ms = time?.millisecondsSinceEpoch;
    var end = draft.type == ItemType.event && !draft.allDay ? draft.end : null;
    if (end != null && draft.time != null && time != null) {
      final length = end.difference(draft.time!);
      end = length.isNegative ? null : time.add(length);
    }
    final title = draft.title.trim();
    return ItemsCompanion(
      title: Value(title.isEmpty ? 'Untitled' : title),
      notes: Value(_clean(draft.notes)),
      category: Value(draft.type.category),
      kind: Value(draft.type.kind),
      fireAt: Value(draft.type == ItemType.alarm ? ms : null),
      startTime: Value(draft.type == ItemType.event ? ms : null),
      deadline: Value(draft.type == ItemType.task || draft.type == ItemType.note
          ? ms
          : null),
      endTime: Value(end?.millisecondsSinceEpoch),
      isAllDay: Value(time != null && draft.allDay),
      isRecurring: Value(rule != null),
      recurrenceRule: Value(rule?.toRule()),
      location: Value(_clean(draft.place)),
      priority: Value(draft.priority.name),
      workspaceId: Value(draft.workspaceId),
      soundUri: Value(draft.soundUri),
    );
  }

  /// The columns that move [item] to [time]. A snooze belongs to the old time.
  ItemsCompanion _movedTo(Item item, DateTime time) {
    final ms = time.millisecondsSinceEpoch;
    final start = item.storedTime;
    final end = item.storedEnd;
    final rule = item.recurrence;
    return ItemsCompanion(
      fireAt: Value(item.type == ItemType.alarm ? ms : null),
      startTime: Value(item.type == ItemType.event ? ms : null),
      deadline: Value(item.type == ItemType.alarm || item.type == ItemType.event
          ? null
          : ms),
      endTime: Value(start == null || end == null
          ? null
          : time.add(end.difference(start)).millisecondsSinceEpoch),
      // A day outside the rule would never come up again.
      recurrenceRule: rule == null || rule.includes(time)
          ? const Value.absent()
          : Value((rule.dayOfMonth != null
                  ? Recurrence.monthly(time.day)
                  : Recurrence.weekly({
                      ...rule.weekdays.where((d) => d != start?.weekday),
                      time.weekday,
                    }))
              .toRule()),
      snoozedUntil: const Value(null),
    );
  }

  /// The same time of day, on the first day where it is still ahead.
  DateTime _nextTime(DateTime time) {
    final now = _now();
    if (time.isAfter(now)) return time;
    return Recurrence.daily
        .firstFrom(now.add(const Duration(minutes: 1)), time: time);
  }

  static String? _clean(String? text) {
    final trimmed = text?.trim() ?? '';
    return trimmed.isEmpty ? null : trimmed;
  }
}

/// How a day without a time is stored.
DateTime endOfDay(DateTime day) =>
    DateTime(day.year, day.month, day.day, 23, 59);

/// The number under which [day] is stored in the log of completed days.
int dayNumber(DateTime day) => day.year * 10000 + day.month * 100 + day.day;
