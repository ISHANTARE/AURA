import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../../../core/log.dart';
import '../../../database/app_database.dart';
import 'item_draft.dart';
import 'item_time.dart';

/// The item was deleted for good in the meantime.
class ItemGone implements Exception {
  const ItemGone();

  @override
  String toString() => 'This item no longer exists.';
}

/// Takes back one change.
typedef Undo = Future<void> Function();

/// Items with what belongs to them, at one moment.
typedef _Snapshot = ({
  Map<String, Item> items,
  Set<ItemReminder> reminders,
  Set<DailyLog> logs,
});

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

  /// Saves a new item. With an [id] of the caller, saving twice makes one item.
  Future<Item> create(ItemDraft draft, {String? id}) async {
    draft = _startingAhead(_withStandardReminder(draft));
    id ??= const Uuid().v4();
    final nowMs = _now().millisecondsSinceEpoch;
    await _db.transaction(() async {
      await _db.into(_db.items).insertOnConflictUpdate(
            _fields(draft).copyWith(
              id: Value(id!),
              parentId: Value(draft.parentId),
              aiTranscript: Value(draft.transcript),
              status: const Value('pending'),
              createdAt: Value(nowMs),
              updatedAt: Value(nowMs),
              deletedAt: const Value(null),
            ),
          );
      await _setReminders(id, draft.effectiveReminders);
    });
    await _changed();
    return _get(id);
  }

  ItemDraft _withStandardReminder(ItemDraft draft) =>
      draft.reminders != null || draft.type == ItemType.alarm
          ? draft
          : draft.copyWith(reminders: {_standardReminder?.call() ?? 0});

  /// A new repeating item starts with the next time that is still ahead, or it
  /// would be late at once.
  ItemDraft _startingAhead(ItemDraft draft) {
    final (time, rule, now) = (draft.time, draft.recurrence, _now());
    if (time == null || rule == null) return draft;
    final due = draft.allDay ? endOfDay(time) : time;
    return due.isAfter(now)
        ? draft
        : draft.movedTo(rule.firstFrom(now, time: due), allDay: draft.allDay);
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
    final files = await _db.itemDao.attachmentsOf(item.id).get();
    await _db.batch((b) => b.insertAll(_db.attachments, [
          // Both items point to the same file. It goes with the last of them.
          for (final file in files)
            file.copyWith(id: const Uuid().v4(), itemId: id),
        ]));
    return id;
  }

  // ── Change ────────────────────────────────────────────────────────────────

  /// Saves [draft] as the item [id]. Taking it back also restores whether it
  /// was done, on or snoozed.
  Future<Undo> edit(String id, ItemDraft draft) async {
    draft = _withStandardReminder(draft);
    final ids = await _withSubtasks(id);
    return _undoable(ids, () async {
      final before = await _get(id);
      // What is done once and now repeats goes on with the next time.
      final goesOn = before.isDone &&
          before.recurrence == null &&
          draft.recurrence != null;
      // "Done" means "off" for an alarm, and an alarm that repeats is not
      // late, however long ago it began.
      final isAlarm = draft.type == ItemType.alarm;
      final wasAlarm = before.type == ItemType.alarm;
      if (goesOn || wasAlarm && !isAlarm) draft = _startingAhead(draft);
      final moved = before.storedTime != draft.time;
      // An alarm that has rung must not ring again because it got a new name.
      final keepsTime = wasAlarm &&
          isAlarm &&
          before.recurrence == null &&
          draft.recurrence == null &&
          !moved;
      await _write(
        id,
        _fields(draft).copyWith(
          // The user is about to type a new one.
          title: draft.title.trim().isEmpty ? const Value.absent() : null,
          fireAt: keepsTime ? const Value.absent() : null,
          snoozedUntil: moved ? const Value(null) : const Value.absent(),
          // What is finished and gets a time ahead should remind.
          status: goesOn ||
                  isAlarm != wasAlarm ||
                  moved && (isAlarm || (draft.time?.isAfter(_now()) ?? false))
              ? const Value('pending')
              : const Value.absent(),
        ),
      );
      await _setReminders(id, draft.effectiveReminders);
      if (before.workspaceId != draft.workspaceId) {
        for (final step in ids.skip(1)) {
          await _write(
              step, ItemsCompanion(workspaceId: Value(draft.workspaceId)));
        }
      }
    });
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

  /// Moves an item to another day and keeps its time of day, unless that has
  /// passed today.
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
    if (dayOf(day) == dayOf(_now())) return moveToToday([id]);
    return reschedule(
        id, DateTime(day.year, day.month, day.day, time.hour, time.minute));
  }

  /// Moves items to today. A time of day that has passed is dropped, or they
  /// would be late again at once.
  Future<Undo> moveToToday(List<String> ids) => _undoable(ids, () async {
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

  /// One extra reminder about the occurrence [due]. The item itself does not
  /// change, so it does not count as edited.
  Future<void> snooze(String id, DateTime until, {DateTime? due}) async {
    await (_db.update(_db.items)..where((t) => t.id.equals(id)))
        .write(ItemsCompanion(
      snoozedUntil: Value(until.millisecondsSinceEpoch),
      snoozedDue: Value(due?.millisecondsSinceEpoch),
    ));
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

      final due = occurrence ??
          (done ? item.timeToComplete(_now()) : item.timeAt(_now()))!;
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
        final rule = item.recurrence;
        if (item.isDone) {
          await _write(id, const ItemsCompanion(status: Value('pending')));
        }
        if (rule == null || day == null || time == null) return;
        await (_db.delete(_db.dailyLogs)
              ..where((l) => l.id.equals('${id}_${dayNumber(day)}')))
            .go();
        // Days after it that are done must not come up again.
        final later = await (_db.select(_db.dailyLogs)
              ..where((l) =>
                  l.itemId.equals(id) &
                  l.logDate.isBiggerThanValue(dayNumber(day)))
              ..limit(1))
            .get();
        // Nor may a day that the rule has left out since change the rule.
        if (later.isNotEmpty || !rule.includes(day)) return;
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
      await _db.itemDao.getById(id) ?? (throw const ItemGone());

  Future<List<String>> _withSubtasks(String id) async => [
        id,
        for (final step in await _db.itemDao.subtasks(id).get()) step.id,
      ];

  /// What says when an item is. One of these is wrong without the others.
  static const _plan = {
    'category', 'kind', 'fireAt', 'startTime', 'deadline', 'endTime', //
    'isAllDay', 'isRecurring', 'recurrenceRule',
  };

  /// Runs [change] on the items [ids] and returns how to take it back. What
  /// the user has edited in between stays as it is.
  Future<Undo> _undoable(
    List<String> ids,
    Future<void> Function() change,
  ) async {
    late final _Snapshot before, after;
    await _db.transaction(() async {
      before = await _snapshot(ids);
      await change();
      after = await _snapshot(ids);
    });
    await _changed(ids);
    return () async {
      await _db.transaction(() async {
        final now = await _snapshot(ids);
        for (final MapEntry(key: id, value: item) in before.items.entries) {
          final old = item.toJson();
          final changed = after.items[id]?.toJson();
          final current = now.items[id]?.toJson();
          final hasNewPlan =
              _plan.any((column) => current?[column] != changed?[column]);
          final restored = changed == null || current == null
              ? item
              : Item.fromJson({
                  for (final MapEntry(key: column, :value) in current.entries)
                    column: value != changed[column] ||
                            hasNewPlan && _plan.contains(column)
                        ? value
                        : old[column],
                });
          // With false, empty fields are restored as well.
          await _db
              .into(_db.items)
              .insertOnConflictUpdate(restored.toCompanion(false));
        }
        if (setEquals(now.reminders, after.reminders)) {
          await (_db.delete(_db.itemReminders)
                ..where((r) => r.itemId.isIn(ids)))
              .go();
          await _db
              .batch((b) => b.insertAll(_db.itemReminders, before.reminders));
        }
        for (final log in after.logs.difference(before.logs)) {
          await _db.delete(_db.dailyLogs).delete(log);
        }
        await _db.batch((b) => b.insertAll(
            _db.dailyLogs, before.logs.difference(after.logs),
            mode: InsertMode.insertOrReplace));
      });
      await _changed();
    };
  }

  Future<_Snapshot> _snapshot(List<String> ids) async => (
        items: {
          for (final item in await (_db.select(_db.items)
                ..where((t) => t.id.isIn(ids)))
              .get())
            item.id: item,
        },
        reminders: (await (_db.select(_db.itemReminders)
                  ..where((r) => r.itemId.isIn(ids)))
                .get())
            .toSet(),
        logs: (await (_db.select(_db.dailyLogs)
                  ..where((l) => l.itemId.isIn(ids)))
                .get())
            .toSet(),
      );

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
      logFailure('Alerts could not be updated', e, stack);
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
      recurrenceRule: rule == null
          ? const Value.absent()
          : Value(rule.moved(start, time).toRule()),
      snoozedUntil: const Value(null),
    );
  }

  /// The same time of day, on the first day where it is still ahead.
  DateTime _nextTime(DateTime time) {
    final now = _now();
    return time.isAfter(now) ? time : nextTimeLike(time, now);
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
