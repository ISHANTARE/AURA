import 'dart:io';

import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/data/attachment_store.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

void main() {
  late AppDatabase db;
  late ItemService items;
  late Directory temp;
  late Directory folder;
  late AttachmentStore store;

  setUp(() async {
    db = AppDatabase.forTesting(NativeDatabase.memory());
    items = ItemService(db, onChanged: (_) async {});
    temp = await Directory.systemTemp.createTemp('aura_test');
    folder = Directory(p.join(temp.path, 'shared_media'));
    store = AttachmentStore(db, folder: () async => folder);
  });
  tearDown(() async {
    await db.close();
    await temp.delete(recursive: true);
  });

  Future<SharedFile> shared(String name) async {
    final file = File(p.join(temp.path, name));
    await file.writeAsString('content of $name');
    return SharedFile(path: file.path, name: name, mimeType: 'application/pdf');
  }

  Future<Item> note() =>
      items.create(const ItemDraft(type: ItemType.note, title: 'Ticket'));
  List<String> files() => folder.existsSync()
      ? [for (final f in folder.listSync()) p.basename(f.path)]
      : [];

  test('keeps the file with its item under a name of its own', () async {
    final item = await note();
    await store.add(item.id, await shared('Ticket.PDF'));

    final row = (await db.itemDao.attachmentsOf(item.id).get()).single;
    expect(row.displayName, 'Ticket.PDF');
    expect(row.fileName, endsWith('.pdf'));
    expect(row.fileName, isNot('Ticket.PDF'));
    expect(files(), [row.fileName]);
  });

  test('a file that cannot be read leaves no trace', () async {
    final item = await note();
    await expectLater(
        store.add(
            item.id,
            const SharedFile(
                path: '/nowhere/x.pdf', name: 'x.pdf', mimeType: 'a/b')),
        throwsA(isA<FileSystemException>()));
    expect(await db.itemDao.attachmentsOf(item.id).get(), isEmpty);
  });

  test('files go when their item is gone, and only then', () async {
    final keep = await note();
    final gone = await note();
    await store.add(keep.id, await shared('keep.pdf'));
    await store.add(gone.id, await shared('gone.pdf'));

    await items.delete(gone.id);
    await store.removeLeftovers();
    expect(files(), hasLength(2), reason: 'undo is still possible');

    await items.undoCreate(gone.id);
    await store.removeLeftovers();
    expect(files(), hasLength(1));
  });
}
