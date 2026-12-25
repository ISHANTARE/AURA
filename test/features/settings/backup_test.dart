import 'dart:convert';

import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:aura/features/settings/domain/backup.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late AppDatabase db;
  late ItemService items;

  AppDatabase open() {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    addTearDown(db.close);
    return db;
  }

  setUp(() {
    db = open();
    items = ItemService(db, onChanged: (_) async {});
  });

  test('everything comes back on another phone', () async {
    final trip = await WorkspaceService(db, items).create('Trip');
    final daily = await items.create(ItemDraft(
      type: ItemType.task,
      title: 'Water plants',
      notes: 'Both rooms',
      time: DateTime(2026, 12, 20, 9),
      recurrence: Recurrence.daily,
      reminders: const {0, 30},
      workspaceId: trip.id,
    ));
    await items.create(
        ItemDraft(type: ItemType.task, title: 'Step', parentId: daily.id));
    await items.complete(daily.id);
    await db.offlineQueueDao
        .add(id: 'q', text: 'later', spokenAt: DateTime(2026, 12, 20));

    final text = await Backup(db).export();
    final other = open();
    final count = await Backup(other).import(text);

    expect(count, 2);
    expect(await other.itemDao.getAllActive(), await db.itemDao.getAllActive());
    expect(await other.workspaceDao.getAll(), await db.workspaceDao.getAll());
    expect(await other.itemDao.getAllReminders(),
        await db.itemDao.getAllReminders());
    expect(await other.itemDao.watchCompletionCount(daily.id).first, 1);
    expect(await other.offlineQueueDao.waiting().get(), hasLength(1));
  });

  test('9 o\'clock stays 9 o\'clock in another time zone', () async {
    await items.create(ItemDraft(
      type: ItemType.event,
      title: 'Class',
      time: DateTime(2026, 12, 20, 9),
      end: DateTime(2026, 12, 20, 10),
    ));
    final data = jsonDecode(await Backup(db).export()) as Map<String, Object?>;
    // As if it had been written three hours further west.
    final row = (data['items']! as List).single as Map<String, Object?>;
    for (final column in ['startTime', 'endTime']) {
      row[column] = (row[column]! as int) + 3 * 3600 * 1000;
    }

    final other = open();
    await Backup(other).import(jsonEncode(data));

    final item = (await other.itemDao.getAllActive()).single;
    expect(item.storedTime, DateTime(2026, 12, 20, 9));
    expect(item.storedEnd, DateTime(2026, 12, 20, 10));
  });

  test('a backup without local times is still read', () async {
    await items.create(ItemDraft(
        type: ItemType.task, title: 'a', time: DateTime(2026, 12, 20, 9)));
    final data = jsonDecode(await Backup(db).export()) as Map<String, Object?>;
    ((data['items']! as List).single as Map).remove('localTimes');
    final other = open();
    await Backup(other).import(jsonEncode(data));
    expect((await other.itemDao.getAllActive()).single.storedTime,
        DateTime(2026, 12, 20, 9));
  });

  test('leaves out what was deleted, and never holds a key', () async {
    final gone =
        await items.create(const ItemDraft(type: ItemType.note, title: 'Old'));
    await items.delete(gone.id);
    final text = await Backup(db).export();
    expect(text, isNot(contains('Old')));
    expect(text.toLowerCase(), isNot(contains('api')));
  });

  test('words that were sorted since do not wait again', () async {
    for (final id in ['sorted', 'deleted', 'waiting']) {
      await db.offlineQueueDao.add(
          id: id, text: id, spokenAt: DateTime(2026, 12, 20), status: 'review');
    }
    final text = await Backup(db).export();
    for (final id in ['sorted', 'deleted']) {
      await items.create(ItemDraft(type: ItemType.task, title: id), id: id);
      await db.offlineQueueDao.remove(id);
    }
    await items.delete('deleted');

    await Backup(db).import(text);

    final waiting = await db.offlineQueueDao.waiting().get();
    expect(waiting.map((w) => w.id), ['waiting']);
  });

  test('importing twice adds nothing, and newer changes stay', () async {
    final item =
        await items.create(const ItemDraft(type: ItemType.note, title: 'One'));
    final text = await Backup(db).export();
    await Future<void>.delayed(const Duration(milliseconds: 5));
    await items.editText(item.id, title: 'Newer');

    expect(await Backup(db).import(text), 0, reason: 'nothing changed');
    expect((await db.itemDao.getAllActive()).single.title, 'Newer');
  });

  test('a workspace that is here under the same name is not made twice',
      () async {
    final trip = await WorkspaceService(db, items).create('Trip');
    await items.create(
        ItemDraft(type: ItemType.note, title: 'Pack', workspaceId: trip.id));
    final text = await Backup(db).export();

    final other = open();
    final here = await WorkspaceService(
            other, ItemService(other, onChanged: (_) async {}))
        .create('trip ');
    await Backup(other).import(text);

    expect((await other.workspaceDao.getAll()).map((w) => w.id), [here.id]);
    expect((await other.itemDao.getAllActive()).single.workspaceId, here.id);
  });

  test('a deleted item can be brought back from a backup', () async {
    final item =
        await items.create(const ItemDraft(type: ItemType.note, title: 'One'));
    final text = await Backup(db).export();
    await items.delete(item.id);
    await Backup(db).import(text);
    expect(await db.itemDao.getAllActive(), hasLength(1));
  });

  test('refuses other files and changes nothing', () async {
    await items.create(const ItemDraft(type: ItemType.note, title: 'Keep'));
    final good = jsonDecode(await Backup(db).export()) as Map<String, Object?>;
    for (final bad in [
      '',
      'hello',
      '[]',
      '{"a": 1}',
      jsonEncode({...good, 'format': 99}),
      jsonEncode({
        ...good,
        'items': [
          ...good['items']! as List,
          {'id': 'x'},
        ],
      }),
    ]) {
      await expectLater(
          Backup(db).import(bad), throwsA(isA<BackupException>()));
    }
    expect(await db.itemDao.getAllActive(), hasLength(1));
  });

  test('an item whose workspace is missing is kept without it', () async {
    final trip = await WorkspaceService(db, items).create('Trip');
    await items.create(
        ItemDraft(type: ItemType.note, title: 'Ticket', workspaceId: trip.id));
    final data = jsonDecode(await Backup(db).export()) as Map<String, Object?>;
    final other = open();
    await Backup(other).import(jsonEncode({...data, 'workspaces': <Object>[]}));
    expect((await other.itemDao.getAllActive()).single.workspaceId, isNull);
  });

  test('refuses values that would break the app', () async {
    final item = await items.create(ItemDraft(
        type: ItemType.task, title: 'a', time: DateTime(2026, 12, 24)));
    final good = jsonDecode(await Backup(db).export()) as Map<String, Object?>;
    final row = {
      ...(good['items']! as List).single as Map<String, Object?>,
    }..remove('localTimes');
    for (final bad in <Map<String, Object?>>[
      {
        'items': [
          {...row, 'deadline': 9000000000000000000}
        ]
      },
      {
        'items': [
          {...row, 'createdAt': -9000000000000000}
        ]
      },
      {
        'items': [
          {...row, 'status': 'lost'}
        ]
      },
      {
        'items': [
          {
            ...row,
            'localTimes': {'deadline': 'soon'}
          }
        ]
      },
      {
        'reminders': [
          {'itemId': item.id, 'minutesBefore': 900000000000}
        ]
      },
      {
        'reminders': [
          {'itemId': item.id, 'minutesBefore': -5}
        ]
      },
    ]) {
      final other = open();
      await expectLater(Backup(other).import(jsonEncode({...good, ...bad})),
          throwsA(isA<BackupException>()),
          reason: '$bad');
      expect(await other.itemDao.getAllActive(), isEmpty);
    }
  });
}
