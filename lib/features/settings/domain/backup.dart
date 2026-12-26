import 'dart:convert';

import 'package:drift/drift.dart';

import '../../../database/app_database.dart';

/// Why a file could not be imported, in words for the user.
class BackupException implements Exception {
  const BackupException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// Everything the user saved as one readable JSON text. Files that were shared
/// into AURA are not part of it, and neither are settings or API keys.
class Backup {
  Backup(this._db);

  final AppDatabase _db;

  static const int _format = 1;

  Future<String> export() => _db.transaction(() async {
        final items = await _db.itemDao.getAllActive();
        final ids = {for (final i in items) i.id};
        final workspaces = await (_db.select(_db.workspaces)
              ..where((w) => w.deletedAt.isNull()))
            .get();
        final reminders = await _db.select(_db.itemReminders).get();
        final logs = await _db.select(_db.dailyLogs).get();
        final waiting = await _db.offlineQueueDao.waiting().get();
        return const JsonEncoder.withIndent(' ').convert({
          'app': 'AURA',
          'format': _format,
          'exportedAt': DateTime.now().toIso8601String(),
          'workspaces': [for (final w in workspaces) w.toJson()],
          'items': [
            for (final i in items) {...i.toJson(), 'localTimes': _local(i)},
          ],
          'reminders': [
            for (final r in reminders)
              if (ids.contains(r.itemId)) r.toJson(),
          ],
          'completedDays': [
            for (final l in logs)
              if (ids.contains(l.itemId)) l.toJson(),
          ],
          'waitingCaptures': [for (final c in waiting) c.toJson()],
        });
      });

  /// What the clock on the wall showed, so that 9 o'clock is still 9 o'clock
  /// on a phone in another time zone.
  static Map<String, String> _local(Item item) => {
        for (final MapEntry(key: column, value: ms) in {
          'fireAt': item.fireAt,
          'deadline': item.deadline,
          'startTime': item.startTime,
          'endTime': item.endTime,
          'snoozedDue': item.snoozedDue,
        }.entries)
          if (ms != null)
            column: DateTime.fromMillisecondsSinceEpoch(ms).toIso8601String(),
      };

  static Item _readItem(Map<String, dynamic> row) => Item.fromJson({
        ...row,
        for (final MapEntry(key: column, value: time)
            in (row['localTimes'] as Map<String, dynamic>? ?? const {}).entries)
          column: DateTime.parse(time as String).millisecondsSinceEpoch,
      });

  /// Adds what is in [text]. Items that are here already stay as they are,
  /// unless the backup has a newer version or they were deleted. Returns how
  /// many items were added or changed.
  Future<int> import(String text) async {
    final data = _read(text);
    List<T> rows<T>(String key, T Function(Map<String, dynamic>) read) => [
          for (final row in data[key] as List? ?? const [])
            read(row as Map<String, dynamic>),
        ];
    final List<Workspace> workspaces;
    final List<Item> items;
    final List<ItemReminder> reminders;
    final List<DailyLog> logs;
    final List<OfflineQueue> waiting;
    try {
      workspaces = rows('workspaces', Workspace.fromJson);
      items = rows('items', _readItem);
      reminders = rows('reminders', ItemReminder.fromJson);
      logs = rows('completedDays', DailyLog.fromJson);
      waiting = rows('waitingCaptures', OfflineQueue.fromJson);
      items.forEach(_check);
      for (final r in reminders) {
        RangeError.checkValueInInterval(r.minutesBefore, 0, 366 * 24 * 60);
      }
    } catch (_) {
      throw const BackupException(
          'This backup is damaged. Nothing was changed.');
    }

    return _db.transaction(() async {
      // A workspace with the same name takes in the items of the backup.
      final sameName = {
        for (final w in await _db.select(_db.workspaces).get())
          if (w.deletedAt == null) w.name.trim().toLowerCase(): w.id,
      };
      final idHere = <String, String>{};
      for (final w in workspaces) {
        final here = await _db.workspaceDao.getById(w.id);
        final other = sameName[w.name.trim().toLowerCase()];
        if (other != null &&
            other != w.id &&
            (here == null || here.deletedAt != null)) {
          idHere[w.id] = other;
          continue;
        }
        if (here == null ||
            here.deletedAt != null ||
            w.updatedAt > here.updatedAt) {
          await _db
              .into(_db.workspaces)
              .insertOnConflictUpdate(w.toCompanion(false));
        }
      }
      final known = {
        for (final w in await _db.select(_db.workspaces).get()) w.id,
      };
      final written = <String>{};
      for (final item in items) {
        final here = await _db.itemDao.getById(item.id);
        if (here != null &&
            here.deletedAt == null &&
            item.updatedAt <= here.updatedAt) {
          continue;
        }
        final workspaceId = idHere[item.workspaceId] ?? item.workspaceId;
        await _db.into(_db.items).insertOnConflictUpdate(
              item.toCompanion(false).copyWith(
                    workspaceId:
                        Value(known.contains(workspaceId) ? workspaceId : null),
                  ),
            );
        written.add(item.id);
      }
      await (_db.delete(_db.itemReminders)
            ..where((r) => r.itemId.isIn(written)))
          .go();
      // An item keeps the id of the words it was made from. Those that were
      // sorted since the backup must not wait again.
      final sorted = {
        for (final item in await (_db.select(_db.items)
              ..where((t) => t.id.isIn([for (final w in waiting) w.id])))
            .get())
          item.id,
      };
      await _db.batch((b) => b
        ..insertAll(_db.itemReminders,
            reminders.where((r) => written.contains(r.itemId)),
            mode: InsertMode.insertOrReplace)
        ..insertAll(
            _db.dailyLogs, logs.where((l) => written.contains(l.itemId)),
            mode: InsertMode.insertOrReplace)
        ..insertAll(
            _db.offlineQueues, waiting.where((w) => !sorted.contains(w.id)),
            mode: InsertMode.insertOrIgnore));
      return written.length;
    });
  }

  /// Throws if a value would break the app later.
  static void _check(Item item) {
    final farAway = DateTime(2200).millisecondsSinceEpoch;
    for (final ms in [
      item.createdAt,
      item.updatedAt,
      item.fireAt,
      item.deadline,
      item.startTime,
      item.endTime,
      item.snoozedUntil,
      item.snoozedDue,
      item.deletedAt,
    ]) {
      if (ms != null) RangeError.checkValueInInterval(ms, 0, farAway);
    }
    if (!const {'pending', 'completed'}.contains(item.status)) {
      throw ArgumentError.value(item.status, 'status');
    }
  }

  Map<String, Object?> _read(String text) {
    Object? data;
    try {
      data = jsonDecode(text);
    } on FormatException {
      data = null;
    }
    if (data is! Map<String, Object?> || data['app'] != 'AURA') {
      throw const BackupException('This is not a backup of AURA.');
    }
    if (data['format'] is! int || data['format']! as int > _format) {
      throw const BackupException(
          'This backup is from a newer version of AURA. Update the app first.');
    }
    return data;
  }
}
