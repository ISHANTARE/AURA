import 'package:aura/app.dart';
import 'package:aura/core/theme/app_icons.dart';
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
      await tap(tester, find.byIcon(AppIcons.add).last);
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
      await tap(tester, find.byIcon(AppIcons.add).last);
      await tap(tester, 'Tap to choose the time');
      await tap(tester, 'OK');
      await back(tester);
      expect(find.text('Discard this alarm?'), findsOneWidget);
      await tap(tester, 'Discard');
      await tap(tester, find.byIcon(AppIcons.add).last);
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
      await tap(tester, AppIcons.add);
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
      expect(find.text('Discard “Half”?'), findsOneWidget);
      await tap(tester, 'Keep editing');
      expect(find.text('Half'), findsOneWidget);
      expect(await db.itemDao.getAllActive(), hasLength(1));
      await closeApp(tester);
    });

    testWidgets('a note is kept if Android ends the app', (tester) async {
      final db = await openApp(tester, phone, const AuraApp());
      await tap(tester, 'Notes');
      await tap(tester, find.byIcon(AppIcons.add).last);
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

  testWidgets('an empty note can be left', (tester) async {
    final db = await openApp(tester, phone, const AuraApp());
    await tap(tester, find.byTooltip('The day after'));
    await tap(tester, find.byTooltip('New task'));
    await tap(tester, 'Note');
    await back(tester);
    expect(written('New note'), findsNothing);
    expect(await db.itemDao.getAllActive(), isEmpty);
    await closeApp(tester);
  });

  testWidgets('undoing a new type keeps what was typed since', (tester) async {
    final db = await openItem(
        tester,
        ItemDraft(
            type: ItemType.task, title: 'Trip', time: inDays(1), notes: 'Old'));
    await tap(tester, 'Note');
    await tester.enterText(find.byType(TextField).last, 'Old, and new words');
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Undo'));
    await settle(tester);
    final item = await parent(db);
    expect(item.type, ItemType.task);
    expect(item.storedTime, inDays(1));
    expect(item.notes, 'Old, and new words');
    await closeApp(tester);
  });

  testWidgets('"Mark as done" pressed twice is done once', (tester) async {
    final db = await openItem(
        tester,
        ItemDraft(
          type: ItemType.task,
          title: 'Water plants',
          time: DateTime(today.year, today.month, today.day, 23, 58),
          recurrence: Recurrence.daily,
        ));
    await tester.enterText(find.byType(TextField).first, 'Water all plants');
    await tester.tap(written('Mark as done'));
    await tester.tap(written('Mark as done'), warnIfMissed: false);
    await settle(tester);
    expect(tester.takeException(), isNull);
    final item = await parent(db);
    expect(dayOf(item.storedTime!), dayOf(inDays(1)));
    expect(find.text('Done: Water all plants'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('"Create" pressed twice makes one workspace', (tester) async {
    final db = await openApp(tester, phone, const AuraApp());
    await tap(tester, 'Workspaces');
    await tap(tester, find.byIcon(AppIcons.add).last);
    await tester.enterText(find.byType(TextField).last, 'Trip');
    await settle(tester);
    await tester.tap(written('Create workspace'));
    await tester.tap(written('Create workspace'), warnIfMissed: false);
    await settle(tester);
    expect(tester.takeException(), isNull);
    expect(await db.workspaceDao.getAll(), hasLength(1));
    await closeApp(tester);
  });

  testWidgets('a repeating task ticked in its workspace shows the next day',
      (tester) async {
    final db = await openApp(tester, phone, const AuraApp(), fill: (db) async {
      final items = ItemService(db, onChanged: (_) async {});
      final trip = await WorkspaceService(db, items).create('Garden');
      await items.create(ItemDraft(
        type: ItemType.task,
        title: 'Water plants',
        time: DateTime(today.year, today.month, today.day, 23, 58),
        recurrence: Recurrence.daily,
        workspaceId: trip.id,
      ));
    });
    await tap(tester, 'Workspaces');
    await tap(tester, 'Garden');
    await tap(tester, find.byType(Checkbox));
    expect(find.textContaining('next: Tomorrow'), findsOneWidget);
    await tester.tap(find.byType(Checkbox), warnIfMissed: false);
    await settle(tester);
    expect(dayOf((await parent(db)).storedTime!), dayOf(inDays(1)));
    await closeApp(tester);
  });

  testWidgets('an archived workspace is still named', (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      final items = ItemService(db, onChanged: (_) async {});
      final workspaces = WorkspaceService(db, items);
      final trip = await workspaces.create('Trip');
      final item = await items.create(ItemDraft(
          type: ItemType.task, title: 'Tickets', workspaceId: trip.id));
      await workspaces.setArchived(trip.id, archived: true);
      phone.route = '/item/${item.id}';
    });
    expect(find.text('Trip (archived)'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('deleting a workspace does not say that it is missing',
      (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      await WorkspaceService(db, ItemService(db, onChanged: (_) async {}))
          .create('Trip');
    });
    await tap(tester, 'Workspaces');
    await tap(tester, 'Trip');
    await tap(tester, find.byTooltip('More'));
    await tester.tap(find.text('Delete'));
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
      expect(find.text('This workspace no longer exists'), findsNothing);
    }
    await closeApp(tester);
  });

  testWidgets('"Move to today" never makes a task late at once',
      (tester) async {
    final db = await openApp(tester, phone, const AuraApp(), fill: (db) async {
      await ItemService(db, onChanged: (_) async {}).create(ItemDraft(
          type: ItemType.task,
          title: 'Call',
          time: DateTime(today.year, today.month, today.day - 1, 0, 0)));
    });
    await tester.longPress(find.text('Call').last);
    await settle(tester);
    await tap(tester, find.widgetWithText(ListTile, 'Move to today'));
    final item = await parent(db);
    expect(dayOf(item.storedTime!), dayOf(today));
    expect(item.isAllDay, isTrue);
    await closeApp(tester);
  });

  testWidgets('an event that repeats keeps its end', (tester) async {
    final db = await openItem(
        tester,
        ItemDraft(
            type: ItemType.event,
            title: 'Class',
            time: inDays(1, 14),
            end: inDays(1, 15)));
    await tap(tester, 'Repeat');
    // The day after the one that was chosen, so the start moves.
    final other = inDays(2).weekday;
    await tap(
        tester, ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'][other - 1]);
    await tap(tester, 'Use these days');
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    final item = await parent(db);
    expect(item.recurrence, Recurrence.weekly([other]));
    expect(item.storedTime, inDays(2, 14));
    expect(
        item.storedEnd!.difference(item.storedTime!), const Duration(hours: 1));
    await closeApp(tester);
  });

  testWidgets('a repeating task is done early only on purpose', (tester) async {
    final db = await openItem(
        tester,
        ItemDraft(
            type: ItemType.task,
            title: 'Water plants',
            time: inDays(1),
            recurrence: Recurrence.daily));
    await tap(tester, 'Mark as done');
    expect(find.text('The next time is tomorrow.'), findsOneWidget);
    await tap(tester, 'Cancel');
    expect((await parent(db)).storedTime, inDays(1));
    await tap(tester, 'Mark as done');
    await tap(tester, find.widgetWithText(FilledButton, 'Done'));
    expect((await parent(db)).storedTime, inDays(2));
    await closeApp(tester);
  });

  testWidgets('a place can be seen and removed on a task, too', (tester) async {
    final db = await openItem(
        tester,
        const ItemDraft(
            type: ItemType.task, title: 'Parcel', place: 'Post office'));
    await tester.enterText(
        find.widgetWithText(TextField, 'Post office'), 'Kiosk');
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect((await parent(db)).location, 'Kiosk');
    await closeApp(tester);
  });

  testWidgets('a filled field still has a name for screen readers',
      (tester) async {
    await openItem(
        tester,
        const ItemDraft(
            type: ItemType.task, title: 'Parcel', notes: 'Bring the card'));
    for (final name in ['Title', 'Notes']) {
      expect(
          find.descendant(
              of: find.bySemanticsLabel(name),
              matching: find.byType(TextField)),
          findsOneWidget,
          reason: name);
    }
    await closeApp(tester);
  });

  testWidgets('an archived workspace says so, and can come back',
      (tester) async {
    final db = await openApp(tester, phone, const AuraApp(), fill: (db) async {
      await WorkspaceService(db, ItemService(db, onChanged: (_) async {}))
          .create('Trip');
    });
    await tap(tester, 'Workspaces');
    await tap(tester, 'Trip');
    await tap(tester, find.byTooltip('More'));
    await tap(tester, 'Archive');
    expect(find.text('Archived'), findsOneWidget);
    expect(await db.workspaceDao.getAll(), isEmpty);
    await tap(tester, 'Undo');
    expect(await db.workspaceDao.getAll(), hasLength(1));
    expect(find.text('Archived'), findsNothing);
    await closeApp(tester);
  });

  for (final hour in const [7, 12, 22]) {
    testWidgets('at $hour:34, an alarm for 6:05 says that it rings tomorrow',
        (tester) async {
      final now = DateTime(today.year, today.month, today.day, hour, 34);
      await openApp(tester, phone, const AuraApp(),
          overrides: [nowProvider.overrideWith(() => _TestClock(now))]);
      await tap(tester, 'Alarms');
      await tap(tester, find.byIcon(AppIcons.add).last);
      await tap(tester, 'Tap to choose the time');
      await chooseTime(tester, 6, 5);
      expect(find.text('6:05 AM'), findsOneWidget);
      expect(find.text('Tomorrow'), findsOneWidget);
      await tap(tester, 'Date');
      await tap(tester, '${today.day}');
      await tap(tester, 'OK');
      expect(find.text('Today'), findsNothing);
      expect(find.text('Tomorrow'), findsOneWidget);
      await closeApp(tester);
    });
  }

  testWidgets('an alarm is not offered a workspace', (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      await ItemService(db, onChanged: (_) async {}).create(
          ItemDraft(type: ItemType.alarm, title: 'Up', time: inDays(1)));
    });
    await tap(tester, 'Alarms');
    await tester.longPress(find.text('Up'));
    await settle(tester);
    expect(find.text('Duplicate'), findsOneWidget);
    expect(find.text('Move to a workspace'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a sound list that does not open changes nothing',
      (tester) async {
    phone.soundsFail = true;
    final db = await openItem(
        tester,
        ItemDraft(
            type: ItemType.alarm,
            title: 'Up',
            time: inDays(1),
            soundUri: 'content://mine'));
    await tap(tester, 'Sound');
    // A message at the bottom would be hidden behind the capture sheet.
    expect(find.byType(AlertDialog), findsOneWidget);
    await tap(tester, 'OK');
    expect((await parent(db)).soundUri, 'content://mine');
    await closeApp(tester);
  });

  testWidgets('without a time, reminders of one day become one',
      (tester) async {
    final db = await openItem(
        tester,
        ItemDraft(
            type: ItemType.task,
            title: 'Call',
            time: inDays(3),
            reminders: const {0, 30, 1440}));
    await tap(tester, find.byTooltip('Remove time'));
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(find.text('On the day, 1 day before'), findsOneWidget);
    final id = (await parent(db)).id;
    expect(await db.itemDao.reminderMinutes(id).get(), [0, 1440]);
    await closeApp(tester);
  });

  testWidgets('"Every month" keeps the chosen day in a short month',
      (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      await ItemService(db,
              onChanged: (_) async {}, now: () => DateTime(2026, 2, 10))
          .create(ItemDraft(
              type: ItemType.task,
              title: 'Rent',
              time: DateTime(2026, 2, 28, 9),
              recurrence: Recurrence.monthly(31)));
    });
    await tap(tester, 'Rent');
    await tap(tester, 'Repeat');
    final choice = find.widgetWithText(ListTile, 'Every month on day 31',
        skipOffstage: false);
    expect(tester.widget<ListTile>(choice).selected, isTrue);
    await closeApp(tester);
  });

  testWidgets('sheets stay clear of the navigation bar', (tester) async {
    tester.view.viewPadding = const FakeViewPadding(bottom: 144);
    tester.view.padding = const FakeViewPadding(bottom: 144);
    await openApp(tester, phone, const AuraApp());
    await tap(tester, 'Workspaces');
    await tap(tester, find.byIcon(AppIcons.add).last);
    final screen = tester.view.physicalSize / tester.view.devicePixelRatio;
    expect(
        tester
            .getBottomLeft(
                find.widgetWithText(FilledButton, 'CREATE WORKSPACE'))
            .dy,
        lessThanOrEqualTo(screen.height - 48));
    await closeApp(tester);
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
    await tap(tester, find.byTooltip('The day after'));
    expect(box().onChanged, isNull);
    await closeApp(tester);
  });

  testWidgets('the chosen day becomes today at midnight', (tester) async {
    final evening = DateTime(2026, 12, 24, 23, 30);
    final clock = _TestClock(evening);
    await openApp(tester, phone, const AuraApp(), overrides: [
      nowProvider.overrideWith(() => clock),
    ]);
    await tap(tester, find.byTooltip('The day after'));
    expect(find.text('Nothing planned'), findsOneWidget);
    clock.moveTo(DateTime(2026, 12, 25, 0, 1));
    await settle(tester);
    expect(find.text('Nothing planned today'), findsOneWidget);
    clock.moveTo(DateTime(2026, 12, 26, 0, 1));
    await settle(tester);
    expect(find.textContaining('Today · Sat, 26'), findsOneWidget,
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
      expect(find.byTooltip('Alarms').hitTestable(), findsNothing);
    }

    await tester.longPress(find.text('Milk'));
    await settle(tester);
    expect(find.text('Duplicate'), findsOneWidget);
    expectCovered();
    await back(tester);
    await tap(tester, 'Workspaces');
    await tap(tester, find.byIcon(AppIcons.add).last);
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
    await tap(tester, find.byIcon(AppIcons.add).last);
    await tester.enterText(find.byType(TextField), 'college ');
    await tester.pump();
    await tap(tester, 'Create workspace');
    expect(find.text('You already have a workspace with this name.'),
        findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Old job');
    await tester.pump();
    expect(find.text('You already have a workspace with this name.'),
        findsNothing);
    await tap(tester, 'Create workspace');
    expect(find.textContaining('in the archive'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'Trip');
    await tester.pump();
    await tap(tester, 'Create workspace');
    expect(await db.workspaceDao.getAll(), hasLength(2));
    await closeApp(tester);
  });
}
