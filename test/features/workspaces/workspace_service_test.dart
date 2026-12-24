import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late ItemService items;
  late WorkspaceService workspaces;
  late int synced;

  setUp(() {
    synced = 0;
    db = AppDatabase.forTesting(NativeDatabase.memory());
    items = ItemService(db, onChanged: (_) async => synced++);
    workspaces = WorkspaceService(db, items);
  });
  tearDown(() => db.close());

  Future<List<String>> names() async =>
      [for (final w in await db.workspaceDao.getAll()) w.name];
  Future<Item> addTo(String workspaceId, String title) => items.create(
      ItemDraft(type: ItemType.task, title: title, workspaceId: workspaceId));

  test('creates workspaces in order, without double names', () async {
    final first = await workspaces.create(' College ', iconKey: 'school');
    await workspaces.create('Work');
    final again = await workspaces.create('college');

    expect(again.id, first.id);
    expect(first.name, 'College');
    expect(first.iconKey, 'school');
    expect(await names(), ['College', 'Work']);
  });

  test('finds a workspace by the name the user says', () async {
    await workspaces.create('College');
    await workspaces.create('IIT Prep');

    Future<String?> find(String name) async =>
        (await workspaces.find(name))?.name;
    expect(await find('college'), 'College');
    expect(await find('my College workspace'), 'College');
    expect(await find('iit prep'), 'IIT Prep');
    expect(await find('prep'), 'IIT Prep');
    expect(await find('coll'), isNull);
    expect(await find('home'), isNull);
    expect(await find(' '), isNull);
  });

  test('renames and recolours', () async {
    final w = await workspaces.create('Colege');
    await workspaces.edit(w.id, name: 'College', colorHex: '#22D3EE');

    final saved = (await db.workspaceDao.getById(w.id))!;
    expect(saved.name, 'College');
    expect(saved.colorHex, '#22D3EE');
  });

  test('archives and brings back', () async {
    final w = await workspaces.create('Old');
    await workspaces.setArchived(w.id, archived: true);
    expect(await names(), isEmpty);
    expect((await db.workspaceDao.archived().get()).single.id, w.id);

    await workspaces.setArchived(w.id, archived: false);
    expect(await names(), ['Old']);
  });

  test('an archived name comes back instead of being made twice', () async {
    final w = await workspaces.create('Old');
    await workspaces.setArchived(w.id, archived: true);

    expect((await workspaces.create('old')).id, w.id);
    expect(await names(), ['Old']);
  });

  test('deleting with its items stops their reminders, and undo works',
      () async {
    final w = await workspaces.create('Trip');
    final item = await addTo(w.id, 'Pack');
    synced = 0;

    final undo = await workspaces.delete(w.id, withItems: true);
    expect(await names(), isEmpty);
    expect(await db.itemDao.getAllActive(), isEmpty);
    expect(synced, 1);

    await undo();
    expect(await names(), ['Trip']);
    expect((await db.itemDao.getAllActive()).single.id, item.id);
  });

  test('deleting without its items keeps them, and undo puts them back',
      () async {
    final w = await workspaces.create('Trip');
    await addTo(w.id, 'Pack');

    final undo = await workspaces.delete(w.id, withItems: false);
    expect((await db.itemDao.getAllActive()).single.workspaceId, isNull);

    await undo();
    expect((await db.itemDao.getAllActive()).single.workspaceId, w.id);
    expect(await names(), ['Trip']);
  });
}
