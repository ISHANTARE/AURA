import 'package:aura/app.dart';
import 'package:aura/core/time/clock.dart';
import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:aura/features/items/presentation/item_tile.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

class _TestClock extends Clock {
  _TestClock(this.start);

  final DateTime start;

  @override
  DateTime build() => start;

  void moveTo(DateTime time) => state = time;
}

/// What the user types must never be lost or changed behind their back.
void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  final today = DateTime.now();
  DateTime inDays(int days, [int hour = 10]) =>
      DateTime(today.year, today.month, today.day + days, hour);

  /// Opens the app with one saved item, and shows that item.
  Future<AppDatabase> openItem(
    WidgetTester tester,
    ItemDraft draft, {
    List<String> steps = const [],
  }) async {
    final db = await openApp(tester, phone, const AuraApp(), fill: (db) async {
      final service = ItemService(db, onChanged: (_) async {});
      final item = await service.create(draft);
      for (final title in steps) {
        await service.create(
            ItemDraft(type: ItemType.task, title: title, parentId: item.id));
      }
      phone.route = '/item/${item.id}';
    });
    expect(find.text(draft.title), findsWidgets);
    return db;
  }

  Future<Item> parent(AppDatabase db) async =>
      (await db.itemDao.getAllActive()).singleWhere((i) => i.parentId == null);

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  Future<void> hide(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.paused,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
  }

  Future<void> show(WidgetTester tester) async {
    for (final state in [
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
  }

  group('a new item', () {
    testWidgets('an alarm that repeats asks for its time first',
        (tester) async {
      final db = await openApp(tester, phone, const AuraApp());
      await tap(tester, 'Alarms');
      await tap(tester, find.byIcon(Icons.add).last);
      await tap(tester, 'Repeat');
      expect(find.byType(TimePickerDialog), findsOneWidget);
      await tap(tester, 'Cancel');
      expect(find.text('Every day'), findsNothing);

      await tap(tester, 'Repeat');
      await tap(tester, 'OK');
      await tap(tester, 'Every day');
      await tap(tester, 'Save');
      final alarm = await parent(db);
      expect(alarm.recurrence, Recurrence.daily);
      expect(alarm.storedTime!.minute, 0);
      expect(alarm.isAllDay, isFalse);
      await closeApp(tester);
    });

    testWidgets('leaving asks first, even if only a time was chosen',
        (tester) async {
      await openApp(tester, phone, const AuraApp());
      await tap(tester, 'Alarms');
      await tap(tester, find.byIcon(Icons.add).last);
      await tap(tester, 'Tap to choose the time');
      await tap(tester, 'OK');
      await back(tester);
      expect(find.text('Discard this alarm?'), findsOneWidget);
      await tap(tester, 'Discard');
      await tap(tester, find.byIcon(Icons.add).last);
      await back(tester);
      expect(find.text('Discard this alarm?'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('a notification does not throw away what was typed',
        (tester) async {
      late String id;
      final db =
          await openApp(tester, phone, const AuraApp(), fill: (db) async {
        id = (await ItemService(db, onChanged: (_) async {}).create(
                const ItemDraft(type: ItemType.task, title: 'From outside')))
            .id;
      });
      await tap(tester, Icons.add);
      await tester.enterText(find.byType(TextField).first, 'Half');
      await tester.pump();

      for (var i = 0; i < 2; i++) {
        phone.route = '/item/$id';
        await phone.call('aura/navigation', 'routeWaiting');
        await settle(tester);
        expect(find.text('From outside'), findsOneWidget);
      }
      await back(tester);
      expect(find.text('Half'), findsOneWidget, reason: 'one page back');

      phone.route = '/';
      await phone.call('aura/navigation', 'routeWaiting');
      await settle(tester);
      expect(find.text('Discard this task?'), findsOneWidget);
      await tap(tester, 'Keep editing');
      expect(find.text('Half'), findsOneWidget);
      expect(await db.itemDao.getAllActive(), hasLength(1));
      await closeApp(tester);
    });

    testWidgets('a note is kept if Android ends the app', (tester) async {
      final db = await openApp(tester, phone, const AuraApp());
      await tap(tester, 'Notes');
      await tap(tester, find.byIcon(Icons.add).last);
      await tester.enterText(find.byType(TextField).last, 'A long thought');
      await tester.pump();
      await hide(tester);
      expect((await parent(db)).notes, 'A long thought');

      await show(tester);
      await tester.enterText(
          find.byType(TextField).last, 'A long thought, finished');
      await back(tester);
      final note = await parent(db);
      expect(note.notes, 'A long thought, finished');
      expect(note.title, 'A long thought, finished');
      await closeApp(tester);
    });
  });

  group('a saved item', () {
    final trip = ItemDraft(
      type: ItemType.event,
      title: 'Trip',
      time: inDays(3),
      end: inDays(3, 12),
      recurrence: Recurrence.daily,
      place: 'Station',
      reminders: const {10, 60},
    );

    testWidgets('gets everything back when a new type is undone',
        (tester) async {
      final db = await openItem(tester, trip);
      final before = await parent(db);
      await tap(tester, 'Note');
      expect((await parent(db)).type, ItemType.note);
      expect((await parent(db)).storedTime, isNull);

      await tap(tester, 'Undo');
      final after = await parent(db);
      expect(after.type, ItemType.event);
      expect(after.storedTime, before.storedTime);
      expect(after.storedEnd, before.storedEnd);
      expect(after.recurrence, before.recurrence);
      expect(after.location, before.location);
      expect(
          (await db.itemDao.reminderMinutes(after.id).get()).toSet(), {10, 60});
      await closeApp(tester);
    });

    testWidgets('says what happens to its steps', (tester) async {
      await openItem(
          tester, const ItemDraft(type: ItemType.task, title: 'Move house'),
          steps: ['Pack']);
      await tap(tester, 'Event');
      expect(find.textContaining('steps are hidden'), findsOneWidget);
      await tap(tester, 'Undo');
      expect(find.text('Pack'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('becomes an alarm only with a time', (tester) async {
      final db = await openItem(
          tester, const ItemDraft(type: ItemType.task, title: 'Tablet'));
      await tap(tester, 'Alarm');
      await tap(tester, 'Cancel');
      await tester.enterText(find.byType(TextField).first, 'Take the tablet');
      await back(tester);
      expect((await parent(db)).type, ItemType.task);
      expect((await parent(db)).title, 'Take the tablet');

      await tap(tester, 'Take the tablet');
      await tap(tester, 'Alarm');
      await tap(tester, 'OK');
      expect((await parent(db)).type, ItemType.alarm);
      expect((await parent(db)).storedTime, isNotNull);
      await closeApp(tester);
    });

    testWidgets('keeps a step that was typed but not added', (tester) async {
      final db = await openItem(
          tester, const ItemDraft(type: ItemType.task, title: 'Move house'));
      await tap(tester, find.widgetWithText(TextField, 'Add a step'));
      await tester.enterText(
          find.widgetWithText(TextField, 'Add a step'), 'Pack');
      await back(tester);
      final steps = [
        for (final i in await db.itemDao.getAllActive())
          if (i.parentId != null) i.title,
      ];
      expect(steps, ['Pack']);
      await closeApp(tester);
    });

    testWidgets('done includes a step that was typed but not added',
        (tester) async {
      final db = await openItem(
          tester, const ItemDraft(type: ItemType.task, title: 'Move house'));
      await tester.enterText(
          find.widgetWithText(TextField, 'Add a step'), 'Pack');
      await tester.pump();
      await tap(tester, 'Mark as done');
      final all = await db.itemDao.getAllActive();
      expect(all, hasLength(2));
      expect(all.every((i) => i.isDone), isTrue);
      await closeApp(tester);
    });

    testWidgets('lets the user type a new name in peace', (tester) async {
      final db = await openItem(
          tester, const ItemDraft(type: ItemType.task, title: 'Old name'));
      await tester.enterText(find.byType(TextField).first, '');
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      expect(find.text('Old name'), findsNothing);
      expect((await parent(db)).title, 'Old name');
      await closeApp(tester);
    });

    testWidgets('says so when it is deleted elsewhere', (tester) async {
      final db = await openItem(
          tester, const ItemDraft(type: ItemType.task, title: 'Shared'));
      final id = (await parent(db)).id;
      await ItemService(db, onChanged: (_) async {}).delete(id);
      await settle(tester);
      expect(find.text('This item no longer exists'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('does not say so when the user deletes it', (tester) async {
      await openItem(
          tester, const ItemDraft(type: ItemType.task, title: 'Mine'));
      await tap(tester, find.byTooltip('More'));
      await tester.tap(find.text('Delete'));
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 20));
        expect(find.text('This item no longer exists'), findsNothing);
      }
      await tap(tester, 'Undo');
      expect(find.text('Mine'), findsOneWidget);
      await closeApp(tester);
    });
  });

  testWidgets('a repeating task cannot be done days ahead', (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      await ItemService(db, onChanged: (_) async {}).create(ItemDraft(
          type: ItemType.task,
          title: 'Water plants',
          time: inDays(0, 23),
          recurrence: Recurrence.daily));
    });
    Checkbox box() => tester.widget(find.descendant(
        of: find.byType(ItemTile), matching: find.byType(Checkbox)));
    expect(box().onChanged, isNotNull);
    await tap(tester, find.byTooltip('A week later'));
    expect(box().onChanged, isNull);
    await closeApp(tester);
  });

  testWidgets('the chosen day becomes today at midnight', (tester) async {
    final evening = DateTime(2026, 12, 24, 23, 30);
    final clock = _TestClock(evening);
    await openApp(tester, phone, const AuraApp(), overrides: [
      nowProvider.overrideWith(() => clock),
    ]);
    await tap(tester, find.bySemanticsLabel(RegExp('^Friday, 25 December')));
    expect(find.text('Nothing planned'), findsOneWidget);
    clock.moveTo(DateTime(2026, 12, 25, 0, 1));
    await settle(tester);
    expect(find.text('Nothing planned today'), findsOneWidget);
    clock.moveTo(DateTime(2026, 12, 26, 0, 1));
    await settle(tester);
    expect(find.textContaining('Today, 26'), findsOneWidget,
        reason: 'today was chosen, so it moves on');
    await closeApp(tester);
  });

  testWidgets('a sheet covers the microphone and the tabs', (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      await ItemService(db, onChanged: (_) async {})
          .create(const ItemDraft(type: ItemType.task, title: 'Milk'));
    });
    void expectCovered() {
      expect(find.byTooltip('Tell AURA').hitTestable(), findsNothing);
      expect(find.text('Alarms').hitTestable(), findsNothing);
    }

    await tester.longPress(find.text('Milk'));
    await settle(tester);
    expect(find.text('Duplicate'), findsOneWidget);
    expectCovered();
    await back(tester);
    await tap(tester, 'Workspaces');
    await tap(tester, find.byIcon(Icons.add).last);
    expectCovered();
    await closeApp(tester);
  });

  testWidgets('a workspace name that exists is refused', (tester) async {
    final db = await openApp(tester, phone, const AuraApp(), fill: (db) async {
      final service =
          WorkspaceService(db, ItemService(db, onChanged: (_) async {}));
      await service.create('College');
      final old = await service.create('Old job');
      await service.setArchived(old.id, archived: true);
    });
    await tap(tester, 'Workspaces');
    await tap(tester, find.byIcon(Icons.add).last);
    await tester.enterText(find.byType(TextField), 'college ');
    await tester.pump();
    await tap(tester, 'Create');
    expect(find.text('You already have a workspace with this name.'),
        findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Old job');
    await tester.pump();
    expect(find.text('You already have a workspace with this name.'),
        findsNothing);
    await tap(tester, 'Create');
    expect(find.textContaining('in the archive'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Trip');
    await tester.pump();
    await tap(tester, 'Create');
    expect(await db.workspaceDao.getAll(), hasLength(2));
    await closeApp(tester);
  });
}
