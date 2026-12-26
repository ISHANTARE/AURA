import 'package:aura/app.dart';
import 'package:aura/core/widgets/layout.dart';
import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  Future<AppDatabase> search(
    WidgetTester tester,
    String words, {
    required Future<void> Function(ItemService items) fill,
  }) async {
    final db = await openApp(tester, phone, const AuraApp(),
        fill: (db) => fill(ItemService(db, onChanged: (_) async {})));
    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), words);
    await settle(tester);
    return db;
  }

  testWidgets('a habit that was missed is done for today', (tester) async {
    final today = DateTime.now();
    final db = await search(tester, 'Stretch',
        fill: (items) => items.create(ItemDraft(
              type: ItemType.task,
              title: 'Stretch',
              time: DateTime(today.year, today.month, today.day - 3, 23, 59),
              allDay: true,
              recurrence: Recurrence.daily,
            )));
    // Made to start ahead, so it is put back to three days ago.
    final item = (await db.itemDao.getAllActive()).single;
    await ItemService(db, onChanged: (_) async {}).reschedule(
        item.id, DateTime(today.year, today.month, today.day - 3, 23, 59));
    await tester.enterText(find.byType(TextField), 'Stretc');
    await settle(tester);
    await tap(tester, find.byType(Checkbox));
    final after = (await db.itemDao.getAllActive()).single;
    expect(dayOf(after.storedTime!),
        DateTime(today.year, today.month, today.day + 1));
    await closeApp(tester);
  });

  testWidgets('says so when there is more than it shows', (tester) async {
    await search(tester, 'Paper', fill: (items) async {
      for (var i = 0; i < 101; i++) {
        await items
            .create(ItemDraft(type: ItemType.note, title: 'Paper number $i'));
      }
    });
    final hint = find.textContaining('first 100');
    await tester.scrollUntilVisible(hint, 2000,
        scrollable: find.descendant(
            of: find.byType(PageList), matching: find.byType(Scrollable)));
    expect(hint, findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Paper number 7');
    await settle(tester);
    expect(find.text('Paper number 7'), findsWidgets);
    expect(hint, findsNothing);
    await closeApp(tester);
  });

  testWidgets('a step can be deleted here, but not moved out of its task',
      (tester) async {
    final db = await search(tester, 'Pack', fill: (items) async {
      final move = await items
          .create(const ItemDraft(type: ItemType.task, title: 'Move house'));
      await items.create(ItemDraft(
          type: ItemType.task, title: 'Pack books', parentId: move.id));
    });
    await tester.longPress(find.text('Pack books'));
    await settle(tester);
    expect(find.text('Move to tomorrow'), findsNothing);
    expect(find.text('Move to a workspace'), findsNothing);
    expect(find.text('Duplicate'), findsNothing);
    await tap(tester, 'Delete');
    expect(await db.itemDao.getAllActive(), hasLength(1));
    await closeApp(tester);
  });

  testWidgets('a step is not found while its task is something else',
      (tester) async {
    await search(tester, 'Pack', fill: (items) async {
      final move = await items
          .create(const ItemDraft(type: ItemType.task, title: 'Move house'));
      await items.create(ItemDraft(
          type: ItemType.task, title: 'Pack books', parentId: move.id));
      await items.edit(
          move.id,
          ItemDraft(
              type: ItemType.event,
              title: 'Move house',
              time: DateTime.now().add(const Duration(days: 1))));
    });
    expect(find.text('Pack books'), findsNothing);
    await closeApp(tester);
  });
}
