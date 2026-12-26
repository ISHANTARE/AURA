import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:drift/drift.dart' hide isNull, isNotNull;
import 'package:drift/native.dart';
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqlite3/sqlite3.dart' as raw;

import 'generated/schema.dart';

void main() {
  late SchemaVerifier verifier;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    verifier = SchemaVerifier(GeneratedHelper());
  });

  void insertItem(
    raw.Database db,
    String id, {
    Map<String, Object?> values = const {},
  }) {
    final row = {
      'id': id,
      'title': id,
      'category': 'reminder',
      'kind': 'task',
      'created_at': 1,
      'updated_at': 1,
      ...values,
    };
    db.execute(
      'INSERT INTO items (${row.keys.join(',')}) '
      'VALUES (${List.filled(row.length, '?').join(',')})',
      row.values.toList(),
    );
  }

  /// Fills a version 5 database with [fill] and opens it with this version.
  Future<AppDatabase> upgrade(void Function(raw.Database db) fill) async {
    final schema = await verifier.schemaAt(5);
    fill(schema.rawDatabase);
    final db = AppDatabase.forTesting(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, 7);
    return db;
  }

  Future<Item> item(AppDatabase db, String id) async =>
      (await db.itemDao.getById(id))!;

  final due = DateTime(2030, 5, 6, 17, 30);

  test('items survive the upgrade unchanged', () async {
    final db = await upgrade((db) {
      db.execute("INSERT INTO workspaces (id, name, created_at, updated_at) "
          "VALUES ('w', 'College', 1, 1)");
      insertItem(db, 'a', values: {
        'workspace_id': 'w',
        'notes': 'Bring the form',
        'priority': 'high',
        'deadline': due.millisecondsSinceEpoch,
        'ai_transcript': 'submit the form',
      });
    });

    final saved = await item(db, 'a');
    expect(saved.title, 'a');
    expect(saved.workspaceId, 'w');
    expect(saved.notes, 'Bring the form');
    expect(saved.priority, 'high');
    expect(saved.storedTime, due);
    expect(saved.isAllDay, isFalse);
    expect(saved.aiTranscript, 'submit the form');
  });

  test('reminders become minutes before the time', () async {
    final db = await upgrade((db) {
      for (final id in ['a', 'weekly', 'forgotten', 'undated']) {
        insertItem(db, id, values: {
          if (id != 'undated') 'deadline': due.millisecondsSinceEpoch,
        });
      }
      void remind(String item, int value, String unit) => db.execute(
          'INSERT INTO reminders_schedule '
          '(id, item_id, offset_value, offset_unit, fire_at) '
          'VALUES (?, ?, ?, ?, 0)',
          ['$item$value$unit', item, value, unit]);
      remind('a', 0, 'minutes');
      remind('a', 2, 'hours');
      remind('a', 1, 'days');
      remind('weekly', -1, 'weekly');
    });

    final reminders = await db.itemDao.getAllReminders();
    expect(reminders['a'], unorderedEquals([0, 120, 1440]));
    expect(reminders['weekly'], [0]);
    expect(reminders['forgotten'], [0], reason: 'it had a time');
    expect(reminders['undated'], isNull);
  });

  test('shared files move out of the notes', () async {
    final db = await upgrade((db) {
      insertItem(db, 'photo', values: {
        'notes': 'Exam plan\n\n[Attachment: /data/app/shared_media/x_1.png]',
        'location': '/data/app/shared_media/x_1.png',
      });
      insertItem(db, 'link', values: {
        'notes': 'A summary',
        'location': 'https://example.com/a',
      });
      insertItem(db, 'event', values: {'kind': 'event', 'location': 'Room 4'});
    });

    final photo = await item(db, 'photo');
    expect(photo.notes, 'Exam plan');
    expect(photo.location, isNull);
    final files = await db.itemDao.attachmentsOf('photo').get();
    expect(files.single.fileName, 'x_1.png');
    expect(files.single.mimeType, 'image/png');

    final link = await item(db, 'link');
    expect(link.notes, 'A summary\n\nhttps://example.com/a');
    expect(link.location, isNull);
    expect((await item(db, 'event')).location, 'Room 4');
  });

  test('a day without a time is recognised', () async {
    final db = await upgrade((db) {
      insertItem(db, 'day', values: {
        'deadline': DateTime(2030, 5, 6, 23, 59).millisecondsSinceEpoch,
      });
      insertItem(db, 'late', values: {
        'deadline': DateTime(2030, 5, 6, 23, 30).millisecondsSinceEpoch,
      });
    });

    expect((await item(db, 'day')).isAllDay, isTrue);
    expect((await item(db, 'late')).isAllDay, isFalse);
  });

  test('repeating items keep repeating and open again', () async {
    final now = DateTime.now();
    final db = await upgrade((db) {
      insertItem(db, 'done', values: {
        'status': 'completed',
        'is_recurring': 1,
        'recurrence_rule': 'custom',
        'deadline':
            DateTime(now.year, now.month, now.day, 8).millisecondsSinceEpoch,
      });
      insertItem(db, 'lecture', values: {
        'kind': 'event',
        'status': 'completed',
        'is_recurring': 1,
        'recurrence_rule': 'daily',
        'start_time':
            DateTime(now.year, now.month, now.day, 8).millisecondsSinceEpoch,
        'end_time':
            DateTime(now.year, now.month, now.day, 9).millisecondsSinceEpoch,
      });
      for (final (id, rule) in [('odd', 'every other day'), ('empty', ' ')]) {
        insertItem(db, id, values: {
          'is_recurring': 1,
          'recurrence_rule': rule,
          'deadline': due.millisecondsSinceEpoch,
        });
      }
      insertItem(db, 'timeless',
          values: {'is_recurring': 1, 'recurrence_rule': 'daily'});
      insertItem(db, 'once', values: {
        'category': 'alarm',
        'kind': 'generic',
        'is_recurring': 1,
        'recurrence_rule': 'SPECIFIC_DATE:2030-05-06',
        'fire_at': due.millisecondsSinceEpoch,
      });
      insertItem(db, 'weekdays', values: {
        'category': 'alarm',
        'kind': 'generic',
        'recurrence_rule': 'DAYS:1,2',
        'fire_at': due.millisecondsSinceEpoch,
      });
    });

    final done = await item(db, 'done');
    expect(done.isOpen, isTrue);
    expect(done.recurrence!.isDaily, isTrue);
    expect(done.storedTime, DateTime(now.year, now.month, now.day + 1, 8));

    final timeless = await item(db, 'timeless');
    expect(timeless.isAllDay, isTrue);
    expect(dayOf(timeless.storedTime!), dayOf(now));

    final lecture = await item(db, 'lecture');
    expect(lecture.storedTime, DateTime(now.year, now.month, now.day + 1, 8));
    expect(lecture.storedEnd, DateTime(now.year, now.month, now.day + 1, 9));

    for (final id in ['odd', 'empty']) {
      expect((await item(db, id)).recurrence!.isDaily, isTrue, reason: id);
    }

    expect((await item(db, 'once')).recurrence, isNull);
    expect((await item(db, 'weekdays')).recurrence!.weekdays, {1, 2});
  });

  test('captures that still wait are kept, finished ones are not', () async {
    final db = await upgrade((db) {
      for (final status in ['pending', 'failed', 'processed']) {
        db.execute(
            'INSERT INTO offline_queues (id, content, status, created_at) '
            'VALUES (?, ?, ?, 1)',
            [status, 'text', status]);
      }
    });

    final waiting = await db.offlineQueueDao.waiting().get();
    expect(waiting.map((q) => q.id), unorderedEquals(['pending', 'failed']));
  });

  test('two connections that upgrade together do not break each other',
      () async {
    final schema = await verifier.schemaAt(5);
    insertItem(schema.rawDatabase, 'a');
    final first = AppDatabase.forTesting(schema.newConnection());
    await first.itemDao.getAllActive();
    await first.close();
    // The second one still believes that it has version 5 in front of it.
    schema.rawDatabase.userVersion = 5;
    final second = AppDatabase.forTesting(schema.newConnection());
    addTearDown(second.close);

    expect((await item(second, 'a')).title, 'a');
  });

  test('a first start that was cut short does not lock the user out', () async {
    final file = raw.sqlite3.openInMemory();
    final whole = AppDatabase.forTesting(
        NativeDatabase.opened(file, closeUnderlyingOnClose: false));
    await whole.itemDao.getAllActive();
    await whole.close();
    file.userVersion = 0;
    final again = AppDatabase.forTesting(NativeDatabase.opened(file));
    addTearDown(again.close);

    expect(await again.itemDao.getAllActive(), isEmpty);
  });

  test('version 6 only gets the new column', () async {
    final schema = await verifier.schemaAt(6);
    insertItem(schema.rawDatabase, 'a', values: {
      'deadline': due.millisecondsSinceEpoch,
      'snoozed_until': due.millisecondsSinceEpoch,
    });
    final db = AppDatabase.forTesting(schema.newConnection());
    addTearDown(db.close);
    await verifier.migrateAndValidate(db, 7);

    final saved = await item(db, 'a');
    expect(saved.storedTime, due);
    expect(saved.snoozedUntil, due.millisecondsSinceEpoch);
    expect(saved.snoozedDue, isNull);
  });
}
