import 'package:aura/database/app_database.dart';
import 'package:aura/features/capture/domain/capture_action.dart';
import 'package:aura/features/capture/domain/capture_saver.dart';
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
  late CaptureSaver saver;

  setUp(() {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    items = ItemService(db, onChanged: (_) async {});
    workspaces = WorkspaceService(db, items);
    saver = CaptureSaver(db, items, workspaces);
  });
  tearDown(() => db.close());

  Understanding milk({String? workspace, bool isSure = true}) => Understanding(
        CreateItem(const ItemDraft(type: ItemType.task, title: 'Buy milk'),
            workspaceName: workspace),
        isSure: isSure,
      );

  test('saves what is clear at once, and can take it back', () async {
    final saved = await saver.saveIfClear(milk());

    expect(saved!.item!.title, 'Buy milk');
    expect((await db.itemDao.getAllActive()).single.title, 'Buy milk');

    await saved.undo!();
    expect(await db.itemDao.getAllActive(), isEmpty);
  });

  test('knows whether a reminder was asked for', () async {
    Future<Set<int>> remindersOf(Set<int>? chosen) async =>
        (await saver.saveItem(ItemDraft(
                type: ItemType.task,
                title: 'Buy milk',
                time: DateTime(2026, 12, 24, 17),
                reminders: chosen)))
            .reminders;
    expect(await remindersOf(null), {0});
    expect(await remindersOf(const {}), isEmpty);
    expect(await remindersOf(const {30}), {30});
  });

  test('puts it into the workspace that was named', () async {
    final college = await workspaces.create('College');
    final saved = await saver.saveIfClear(milk(workspace: 'college'));

    expect(saved!.item!.workspaceId, college.id);
  });

  test('asks before it saves a guess', () async {
    expect(await saver.saveIfClear(milk(isSure: false)), isNull);
    expect(await db.itemDao.getAllActive(), isEmpty);
  });

  test('asks before it makes a new workspace', () async {
    expect(await saver.saveIfClear(milk(workspace: 'Home')), isNull);
    expect(await db.workspaceDao.getAll(), isEmpty);
  });

  test('never deletes or creates a workspace by itself', () async {
    await items.create(const ItemDraft(type: ItemType.task, title: 'Milk'));
    for (final action in <CaptureAction>[
      const DeleteByName(DeleteKind.item, 'Milk'),
      const CreateWorkspace('Trip'),
      const NotAnAction(),
    ]) {
      expect(
          await saver.saveIfClear(Understanding(action, isSure: true)), isNull);
    }
    expect(await db.itemDao.getAllActive(), hasLength(1));
    expect(await db.workspaceDao.getAll(), isEmpty);
  });

  test('saves into a new workspace after a yes, and takes back both', () async {
    final saved = await saver.saveReviewed(
        const ItemDraft(type: ItemType.task, title: 'Pack'),
        newWorkspace: 'Trip');
    final trip = (await db.workspaceDao.getAll()).single;
    expect((trip.name, saved.item!.workspaceId), ('Trip', trip.id));

    await saved.undo!();
    expect(await db.workspaceDao.getAll(), isEmpty);
    expect(await db.itemDao.getAllActive(), isEmpty);
  });

  test('says when a workspace exists already, and undo leaves it', () async {
    final trip = await workspaces.create('Trip');
    var saved = await saver.createWorkspace('trip');
    expect(saved.message, contains('already'));
    expect(saved.undo, isNull, reason: 'nothing has changed');
    expect(await db.workspaceDao.getAll(), hasLength(1));

    await workspaces.setArchived(trip.id, archived: true);
    saved = await saver.createWorkspace('trip');
    expect(saved.message, contains('archive'));
    expect(await db.workspaceDao.getAll(), hasLength(1));
    await saved.undo!();
    expect(await db.workspaceDao.getAll(), isEmpty);
  });

  test('finds what the user may want to delete by its title', () async {
    Future<Item> add(String title, {String? notes, ItemType? type}) =>
        items.create(
            ItemDraft(type: type ?? ItemType.task, title: title, notes: notes));
    await add('Weekly groceries', notes: 'milk, eggs');
    await add('Buy milk');
    await add('Milk');
    await add('Call mom');

    Future<List<String>> find(String name) async =>
        [for (final i in await saver.findItems(name)) i.title];
    expect(await find('milk'), ['Milk', 'Buy milk']);
    expect(await find('the milk task'), ['Milk', 'Buy milk']);
    expect(await find('call mom'), ['Call mom']);
    expect(await find('dentist'), isEmpty);
  });
}
