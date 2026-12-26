import 'package:drift/drift.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../features/items/domain/recurrence.dart';
import '../app_database.dart';

/// Upgrades any older database to version 6 (version 2.2 of the app).
///
/// Version 6 stores reminders and attachments in tables of their own, and
/// drops seven tables that nothing read. Written in plain SQL where it reads
/// old columns, because the Dart classes only know the new ones.
///
/// Must run in a transaction with foreign keys off. Safe to repeat.
Future<void> migrateToV6(AppDatabase db, Migrator m, int from) async {
  final itemColumns = await columnsOf(db, 'items');
  // Another connection finished first.
  if (itemColumns.contains('is_all_day')) return;

  // Version 1 had no items table that can be read any more.
  if (itemColumns.isEmpty) {
    await m.createAll();
    return;
  }

  // Columns that came with versions 3 and 4.
  for (final column in ['parent_id', 'sound_uri']) {
    if (!itemColumns.contains(column)) {
      await db.customStatement('ALTER TABLE items ADD COLUMN $column TEXT');
    }
  }

  await m.createTable(db.itemReminders);
  await m.createTable(db.attachments);
  await m.createTable(db.dailyLogs);
  await m.createTable(db.offlineQueues);

  await _moveReminders(db);
  await _moveAttachments(db);
  await _repairRepetition(db);

  // Older indexes are recreated from the current definitions.
  for (final index in db.allSchemaEntities.whereType<Index>()) {
    await db.customStatement('DROP INDEX IF EXISTS ${index.entityName}');
  }
  await m.alterTable(TableMigration(
    db.items,
    newColumns: [
      db.items.isAllDay,
      db.items.snoozedUntil,
      db.items.snoozedDue,
    ],
  ));
  await m.alterTable(TableMigration(db.dailyLogs));
  for (final index in db.allSchemaEntities.whereType<Index>()) {
    await m.createIndex(index);
  }

  await _markAllDay(db);
  await _rollRepeatingItems(db);

  await db
      .customStatement("DELETE FROM offline_queues WHERE status = 'processed'");
  for (final table in [
    'notification_logs',
    'reminders_schedule',
    'shared_contents',
    'ai_actions_logs',
    'notes',
    'sync_queues',
    'workspace_sections',
  ]) {
    await db.customStatement('DROP TABLE IF EXISTS $table');
  }
}

Future<Set<String>> columnsOf(AppDatabase db, String table) async {
  final rows = await db.customSelect('PRAGMA table_info($table)').get();
  return rows.map((r) => r.read<String>('name')).toSet();
}

/// The old schedule had one row per notification. Zero means "at the time",
/// and -1 marked the days of a weekly alarm.
Future<void> _moveReminders(AppDatabase db) async {
  if ((await columnsOf(db, 'reminders_schedule')).isNotEmpty) {
    await db.customStatement('''
      INSERT OR IGNORE INTO item_reminders (item_id, minutes_before)
      SELECT item_id, max(offset_value, 0) *
        CASE offset_unit WHEN 'days' THEN 1440 WHEN 'hours' THEN 60 ELSE 1 END
      FROM reminders_schedule WHERE item_id IN (SELECT id FROM items)''');
  }
  // Some screens saved a time without a reminder. The user expects one.
  await db.customStatement('''
    INSERT OR IGNORE INTO item_reminders (item_id, minutes_before)
    SELECT id, 0 FROM items
    WHERE deleted_at IS NULL AND kind <> 'note' AND id NOT IN
        (SELECT item_id FROM item_reminders)
      AND coalesce(fire_at, start_time, deadline) IS NOT NULL''');
  await db.customStatement('''
    UPDATE items SET fire_at = coalesce(deadline, start_time)
    WHERE category = 'alarm' AND fire_at IS NULL''');
}

final _attachmentTag = RegExp(r'\s*\[Attachment:\s*([^\]]+)\]');

/// Shared files used to be a path in the notes and in the place.
Future<void> _moveAttachments(AppDatabase db) async {
  final rows = await db
      .customSelect('SELECT id, notes, location, created_at FROM items '
          "WHERE notes LIKE '%[Attachment:%' OR location LIKE '/%' "
          "OR location LIKE 'http%'")
      .get();
  for (final row in rows) {
    final id = row.read<String>('id');
    var notes = row.readNullable<String>('notes');
    var place = row.readNullable<String>('location');
    var path = _attachmentTag.firstMatch(notes ?? '')?.group(1)?.trim();
    notes = notes?.replaceAll(_attachmentTag, '').trim();
    if (place != null && place.startsWith('/')) {
      path ??= place;
      place = null;
    } else if (place != null && place.startsWith('http')) {
      if (!(notes ?? '').contains(place)) {
        notes = [if (notes?.isNotEmpty ?? false) notes, place].join('\n\n');
      }
      place = null;
    }
    if (path != null) {
      await db.customInsert(
        'INSERT INTO attachments '
        '(id, item_id, file_name, display_name, mime_type, created_at) '
        'VALUES (?, ?, ?, ?, ?, ?)',
        variables: [
          Variable(const Uuid().v4()),
          Variable(id),
          Variable(p.posix.basename(path)),
          Variable('Attachment${p.posix.extension(path)}'),
          Variable(_mimeType(path)),
          Variable(row.read<int>('created_at')),
        ],
      );
    }
    await db.customUpdate(
      'UPDATE items SET notes = ?, location = ? WHERE id = ?',
      variables: [
        Variable(notes == null || notes.isEmpty ? null : notes),
        Variable(place),
        Variable(id),
      ],
    );
  }
}

String _mimeType(String path) =>
    switch (p.posix.extension(path).toLowerCase()) {
      '.jpg' || '.jpeg' => 'image/jpeg',
      '.png' => 'image/png',
      '.webp' => 'image/webp',
      '.gif' => 'image/gif',
      '.pdf' => 'application/pdf',
      '.mp4' => 'video/mp4',
      '.mp3' => 'audio/mpeg',
      '.m4a' => 'audio/mp4',
      _ => 'application/octet-stream',
    };

/// Older versions treated every rule they did not know as daily, and stored
/// one-time alarms as a rule with a date.
Future<void> _repairRepetition(AppDatabase db) async {
  await db.customStatement('''
    UPDATE items SET is_recurring = 0, recurrence_rule = NULL
    WHERE recurrence_rule LIKE 'SPECIFIC_DATE:%' OR trim(recurrence_rule) = 'DAYS:'
  ''');
  await db.customStatement(
      "UPDATE items SET is_recurring = 1 WHERE recurrence_rule LIKE 'DAYS:%'");
  final rules = await db
      .customSelect('SELECT DISTINCT recurrence_rule AS rule FROM items '
          'WHERE is_recurring = 1')
      .get();
  for (final row in rules) {
    final rule = row.read<String?>('rule');
    // Any day will do as an anchor, only the words matter here.
    if (Recurrence.parse(rule, anchor: DateTime(2000)) != null) continue;
    await db.customStatement(
        "UPDATE items SET recurrence_rule = 'daily' "
        'WHERE is_recurring = 1 AND recurrence_rule IS ?',
        [rule]);
  }
}

/// "No time" used to be saved as one minute to midnight.
Future<void> _markAllDay(AppDatabase db) async {
  final rows = await (db.select(db.items)
        ..where((t) =>
            t.deadline.isNotNull() &
            t.category.isNotValue('alarm') &
            t.kind.isNotValue('event')))
      .get();
  for (final item in rows) {
    final due = DateTime.fromMillisecondsSinceEpoch(item.deadline!);
    if (due.hour == 23 && due.minute == 59) {
      await (db.update(db.items)..where((t) => t.id.equals(item.id)))
          .write(const ItemsCompanion(isAllDay: Value(true)));
    }
  }
}

/// A repeating item used to be completed until a daily job reopened it. Now
/// it stays open, and its time moves to the next occurrence.
Future<void> _rollRepeatingItems(AppDatabase db) async {
  final now = DateTime.now();
  final rows = await (db.select(db.items)
        ..where((t) => t.isRecurring & t.category.isNotValue('alarm')))
      .get();
  for (final item in rows) {
    final ms = item.deadline ?? item.startTime ?? item.fireAt;
    final time = ms == null
        ? DateTime(now.year, now.month, now.day, 23, 59)
        : DateTime.fromMillisecondsSinceEpoch(ms);
    final rule = Recurrence.parse(item.recurrenceRule, anchor: time);
    if (rule == null) continue;
    final done = item.status == 'completed';
    if (ms != null && !done) continue;
    final next = rule.firstFrom(
        done ? DateTime(now.year, now.month, now.day + 1) : time,
        time: time);
    await (db.update(db.items)..where((t) => t.id.equals(item.id))).write(
      ItemsCompanion(
        status: const Value('pending'),
        isAllDay: ms == null ? const Value(true) : const Value.absent(),
        deadline: item.kind == 'event'
            ? const Value.absent()
            : Value(next.millisecondsSinceEpoch),
        startTime: item.kind == 'event'
            ? Value(next.millisecondsSinceEpoch)
            : const Value.absent(),
        endTime: ms == null || item.endTime == null
            ? const Value.absent()
            : Value(item.endTime! + next.millisecondsSinceEpoch - ms),
      ),
    );
  }
}
