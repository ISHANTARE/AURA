import 'dart:io';

import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift_dev/api/migrations_native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;

import 'generated/schema.dart';

/// The app, the capture sheet and background work each open the same file,
/// often at the same moment.
void main() {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  late Directory folder;
  final verifier = SchemaVerifier(GeneratedHelper());

  setUp(() => folder = Directory.systemTemp.createTempSync('aura_db'));
  tearDown(() => folder.deleteSync(recursive: true));

  /// Opens [file] twice at once and closes both when [use] is done.
  Future<void> together(
      File file, Future<void> Function(List<AppDatabase> both) use) async {
    final both = [AppDatabase.at(file), AppDatabase.at(file)];
    try {
      await use(both);
    } finally {
      await Future.wait([for (final db in both) db.close()]);
    }
  }

  for (final version in [0, 5, 6]) {
    test('can open version $version together', () async {
      for (var round = 0; round < 8; round++) {
        final file = File(p.join(folder.path, '$round.db'));
        if (version > 0) {
          final old = await verifier.schemaAt(version);
          old.rawDatabase
            ..execute("INSERT INTO items (id, title, category, kind, "
                "created_at, updated_at) VALUES ('a', 'a', 'x', 'task', 1, 1)")
            ..execute('VACUUM INTO ?', [file.path]);
          old.close();
        }
        await together(file, (both) async {
          final found = await Future.wait(
              [for (final db in both) db.itemDao.getAllActive()]);
          expect(found.map((items) => items.length),
              everyElement(version == 0 ? 0 : 1),
              reason: 'round $round');
        });
      }
    });
  }

  test('can save at the same moment', () async {
    await together(File(p.join(folder.path, 'a.db')), (both) async {
      await both.first.itemDao.getAllActive();
      final services = [
        for (final db in both) ItemService(db, onChanged: (_) async {}),
      ];
      await Future.wait([
        for (var i = 0; i < 40; i++)
          for (final items in services)
            () async {
              final item = await items
                  .create(ItemDraft(type: ItemType.task, title: 'Item $i'));
              await items.complete(item.id);
            }(),
      ]);
      expect(await both.first.itemDao.getAllActive(), hasLength(80));
    });
  });

  test('"delete everything" leaves no text in any file', () async {
    final file = File(p.join(folder.path, 'a.db'));
    await together(file, (both) async {
      final items = ItemService(both.first, onChanged: (_) async {});
      for (var i = 0; i < 50; i++) {
        await items.create(ItemDraft(
            type: ItemType.note, title: 'Secret', notes: 'secretword' * 50));
      }
      await both.last.itemDao.getAllActive();
      await both.first.wipeAllData();
      for (final f in folder.listSync().whereType<File>()) {
        expect(String.fromCharCodes(f.readAsBytesSync()),
            isNot(contains('secretword')),
            reason: p.basename(f.path));
      }
    });
  });
}
