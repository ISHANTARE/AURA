import 'package:aura/app.dart';
import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

/// The page of a saved item keeps every change at once. So it says what else
/// has changed, and there is a way back.
void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  final today = DateTime.now();
  DateTime inDays(int days, [int hour = 10]) =>
      DateTime(today.year, today.month, today.day + days, hour);

  late String id;
  Future<AppDatabase> open(
    WidgetTester tester,
    ItemDraft draft, {
    String? step,
    Size size = const Size(411, 890),
    Future<void> Function(ItemService items)? then,
  }) =>
      openApp(tester, phone, const AuraApp(), size: size, fill: (db) async {
        final items = ItemService(db, onChanged: (_) async {});
        await WorkspaceService(db, items).create('College');
        id = (await items.create(draft)).id;
        if (step != null) {
          await items.create(
              ItemDraft(type: ItemType.task, title: step, parentId: id));
        }
        await then?.call(items);
        phone.route = '/item/$id';
      });

  Future<Item> saved(AppDatabase db) async => (await db.itemDao.getById(id))!;

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  final gym = ItemDraft(
    type: ItemType.task,
    title: 'Gym',
    // The next Monday, so that the calendar below can choose the day after.
    time: inDays(8 - today.weekday, 18),
    recurrence: Recurrence.weekly(const [1, 3, 5]),
    reminders: const {30},
  );

  testWidgets('another date moves one day of the week, and can be undone',
      (tester) async {
    final db = await open(tester, gym);
    final before = await saved(db);
    await tap(tester, 'Date');
    await tap(tester, Icons.edit_outlined);
    final day = inDays(9 - today.weekday);
    await tester.enterText(find.byType(TextField).last,
        '${'${day.month}'.padLeft(2, '0')}/${'${day.day}'.padLeft(2, '0')}/${day.year}');
    await tap(tester, 'OK');
    expect((await saved(db)).recurrence, Recurrence.weekly(const [2, 3, 5]));
    expect(find.text('Repeats: Tue, Wed, Fri · Gym'), findsOneWidget);
    await tap(tester, 'Undo');
    final after = await saved(db);
    expect(after.recurrence, before.recurrence);
    expect(after.storedTime, before.storedTime);
    await closeApp(tester);
  });

  testWidgets('removing the date can be undone', (tester) async {
    final db = await open(tester, gym);
    final before = await saved(db);
    await tap(tester, find.byTooltip('Remove date'));
    expect((await saved(db)).storedTime, isNull);
    expect(find.text('Date and repetition removed · Gym'), findsOneWidget);
    await tap(tester, 'Undo');
    final after = await saved(db);
    expect(after.storedTime, before.storedTime);
    expect(after.recurrence, before.recurrence);
    expect((await db.itemDao.reminderMinutes(id).get()), [30]);
    await closeApp(tester);
  });

  testWidgets('a way back is not offered any more after the next change',
      (tester) async {
    await open(tester, gym);
    await tap(tester, find.byTooltip('Remove repeat'));
    expect(find.text('Undo'), findsOneWidget);
    // Words are not part of it.
    await tester.enterText(find.widgetWithText(TextField, 'Gym'), 'Gym 2');
    await settle(tester);
    expect(find.text('Undo'), findsOneWidget);
    await tap(tester, 'Time');
    await tap(tester, 'AM');
    await tap(tester, 'OK');
    expect(find.text('Undo'), findsNothing);
    await closeApp(tester);
  });

  for (final typesAtOnce in [false, true]) {
    testWidgets(
        'typing does not bring back an old time'
        '${typesAtOnce ? ', even while it is being saved' : ''}',
        (tester) async {
      // Android needs a moment for the new plan, so what the database says
      // arrives before the change is finished.
      phone.alerts.delay = const Duration(milliseconds: 100);
      final db =
          await openApp(tester, phone, const AuraApp(), fill: (db) async {
        final items =
            ItemService(db, onChanged: (_) async {}, now: () => inDays(-31));
        id = (await items.create(ItemDraft(
                type: ItemType.alarm,
                title: 'Pills',
                time: inDays(-30, 0),
                recurrence: Recurrence.weekly([inDays(3).weekday]))))
            .id;
        phone.route = '/item/$id';
      });
      await tester.tap(find.text('Task'));
      await tester.pump(const Duration(milliseconds: 10));
      if (!typesAtOnce) await settle(tester);
      await tester.enterText(
          find.widgetWithText(TextField, 'Pills'), 'Pills at breakfast');
      await tester.pump(const Duration(seconds: 1));
      await settle(tester);
      final item = await saved(db);
      expect(item.title, 'Pills at breakfast');
      expect(item.storedTime, inDays(3, 0));
      expect(item.isOverdueAt(DateTime.now()), isFalse);
      await closeApp(tester);
    });
  }

  testWidgets('undoing a change also brings back on, done and snoozed',
      (tester) async {
    // An alarm that is off stays off.
    var db = await open(
        tester,
        ItemDraft(
            type: ItemType.alarm,
            title: 'Work',
            time: inDays(1, 6),
            recurrence: Recurrence.daily),
        then: (items) => items.setAlarmOn(id, on: false));
    await tap(tester, find.byTooltip('Remove repeat'));
    await tap(tester, 'Undo');
    expect((await saved(db)).recurrence, Recurrence.daily);
    expect((await saved(db)).isDone, isTrue);
    await closeApp(tester);

    // What was done stays done.
    phone = FakePhone();
    db = await open(
        tester, ItemDraft(type: ItemType.task, title: 'Exam', time: inDays(2)),
        then: (items) => items.complete(id));
    await tap(tester, find.byTooltip('Remove date'));
    await tap(tester, 'Undo');
    expect((await saved(db)).isDone, isTrue);
    await closeApp(tester);

    // A snooze is still to come.
    phone = FakePhone();
    db = await open(
        tester, ItemDraft(type: ItemType.task, title: 'Call', time: inDays(1)),
        then: (items) => items.snooze(id, inDays(2)));
    await tap(tester, find.byTooltip('Remove date'));
    expect((await saved(db)).snoozedUntil, isNull);
    await tap(tester, 'Undo');
    expect((await saved(db)).snoozedUntil, isNotNull);
    await closeApp(tester);
  });

  testWidgets('undo leaves a name that was typed just before', (tester) async {
    final db = await open(tester, gym);
    await tester.enterText(find.widgetWithText(TextField, 'Gym'), 'Swim');
    await tester.pump();
    await tester.tap(find.byTooltip('Remove date'));
    await settle(tester);
    await tap(tester, 'Undo');
    expect((await saved(db)).title, 'Swim');
    expect((await saved(db)).recurrence, gym.recurrence);
    await closeApp(tester);
  });

  testWidgets('an end some days later is not cut by a look at it',
      (tester) async {
    final db = await open(
        tester,
        ItemDraft(
            type: ItemType.event,
            title: 'Fair',
            time: inDays(1, 7),
            end: inDays(3, 9)));
    expect(find.textContaining(' 9:00 AM'), findsWidgets);
    await tap(tester, 'Ends');
    await tap(tester, 'OK');
    await tester.pump(const Duration(seconds: 1));
    expect((await saved(db)).storedEnd, inDays(3, 9));
    // Another time stays on that day.
    await tap(tester, 'Ends');
    await tap(tester, 'PM');
    await tap(tester, 'OK');
    await tester.pump(const Duration(seconds: 1));
    expect((await saved(db)).storedEnd, inDays(3, 21));
    await closeApp(tester);
  });

  testWidgets('a date far ahead can be changed', (tester) async {
    await open(
        tester,
        ItemDraft(
            type: ItemType.task,
            title: 'Open the time capsule',
            time: DateTime(today.year + 60, 5, 5, 10)));
    await tap(tester, 'Date');
    expect(tester.takeException(), isNull);
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a first date takes nothing away', (tester) async {
    await open(tester, const ItemDraft(type: ItemType.task, title: 'Call'));
    await tap(tester, 'Date');
    await tap(tester, 'OK');
    expect(find.text('Undo'), findsNothing);
    // The time of a day is something that can be missed.
    await tap(tester, 'Time');
    await tap(tester, 'OK');
    await tap(tester, find.byTooltip('Remove time'));
    expect(find.text('Time removed · Call'), findsOneWidget);
    // There is time to read the message and to reach the button.
    await tester.pump(const Duration(seconds: 6));
    await tap(tester, 'Undo');
    expect(find.byTooltip('Remove time'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('undoing a new type keeps what was changed since',
      (tester) async {
    final db = await open(
        tester, ItemDraft(type: ItemType.task, title: 'Lab', time: inDays(2)));
    await tap(tester, 'Event');
    await tester.enterText(find.widgetWithText(TextField, 'Place'), 'Room 5');
    await tester.pump(const Duration(seconds: 1));
    await tap(tester, 'Workspace');
    await tap(tester, 'College');
    await tap(tester, 'Undo');
    final item = await saved(db);
    expect(item.type, ItemType.task);
    expect(item.location, 'Room 5');
    expect(item.workspaceId, isNotNull);
    await closeApp(tester);
  });

  testWidgets('days that were chosen count, however the list is closed',
      (tester) async {
    final db = await open(
        tester, ItemDraft(type: ItemType.task, title: 'Run', time: inDays(1)));
    await tap(tester, 'Repeat');
    await tap(tester, find.widgetWithText(FilterChip, 'Mon'));
    await tap(tester, find.widgetWithText(FilterChip, 'Thu'));
    await back(tester);
    await tester.pump(const Duration(seconds: 1));
    expect((await saved(db)).recurrence, Recurrence.weekly(const [1, 4]));

    await tap(tester, 'Remind');
    await tap(tester, '1 hour before');
    await back(tester);
    await tester.pump(const Duration(seconds: 1));
    expect(await db.itemDao.reminderMinutes(id).get(), contains(60));
    await closeApp(tester);
  });

  testWidgets('says that no reminder will come for a time that has passed',
      (tester) async {
    await open(
        tester,
        ItemDraft(
            type: ItemType.task,
            title: 'Call',
            time: today.subtract(const Duration(minutes: 2)),
            reminders: const {0}));
    expect(find.textContaining('no reminder will come'), findsOneWidget);
    await closeApp(tester);

    await open(
        tester, ItemDraft(type: ItemType.task, title: 'Call', time: inDays(1)));
    expect(find.textContaining('no reminder will come'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('says nothing of the kind after the reminder has come',
      (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      final items =
          ItemService(db, onChanged: (_) async {}, now: () => inDays(-1));
      id = (await items.create(ItemDraft(
              type: ItemType.task,
              title: 'Call',
              time: today.subtract(const Duration(minutes: 2)))))
          .id;
      phone.route = '/item/$id';
    });
    final warning = find.textContaining('no reminder will come');
    expect(warning, findsNothing);
    await tester.enterText(find.widgetWithText(TextField, 'Call'), 'Call Dad');
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(warning, findsNothing);
    // Another time that has passed is new.
    await tap(tester, find.byTooltip('Remove time'));
    await tap(tester, 'Undo');
    await tap(tester, 'Time');
    await tap(tester, Icons.keyboard_outlined);
    await tester.enterText(find.byType(TextField).at(0), '12');
    await tester.enterText(find.byType(TextField).at(1), '00');
    await tap(tester, 'AM');
    await tap(tester, 'OK');
    expect(warning, findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('says that a reminder that was added too late will not come',
      (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      final items =
          ItemService(db, onChanged: (_) async {}, now: () => inDays(-1));
      id = (await items.create(ItemDraft(
              type: ItemType.task,
              title: 'Call',
              time: today.subtract(const Duration(minutes: 2)),
              reminders: const {})))
          .id;
      phone.route = '/item/$id';
    });
    final warning = find.textContaining('no reminder will come');
    expect(warning, findsNothing);
    await tap(tester, 'Remind');
    await tap(tester, 'At the time');
    await back(tester);
    await tester.pump(const Duration(seconds: 1));
    await settle(tester);
    expect(warning, findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('saving says that no reminder will come, too', (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      await ItemService(db, onChanged: (_) async {}).create(ItemDraft(
          type: ItemType.task,
          title: 'Late',
          time: inDays(-1),
          reminders: const {0}));
    });
    await tester.longPress(find.text('Late'));
    await settle(tester);
    await tap(tester, find.widgetWithText(ListTile, 'Move to today'));
    // Ahead of the usual time in the morning, there still is one.
    final isTooLate = isTooLateToRemind(today, today) && today.hour >= 10;
    expect(find.textContaining('Moved to today'), findsOneWidget);
    expect(find.textContaining('no reminder will come'),
        isTooLate ? findsOneWidget : findsNothing);
    await closeApp(tester);
  });

  group('the new name of a step', () {
    const move = ItemDraft(type: ItemType.task, title: 'Move house');
    final field = find.descendant(
        of: find.byType(AlertDialog), matching: find.byType(TextField));

    testWidgets('is not lost by going back', (tester) async {
      final db = await open(tester, move, step: 'Pack');
      await tap(tester, 'Pack');
      await back(tester);
      expect(field, findsNothing, reason: 'nothing was typed');

      await tap(tester, 'Pack');
      await tester.enterText(field, 'Pack the books');
      await tester.pump();
      await back(tester);
      await tap(tester, 'Keep editing');
      expect(field, findsOneWidget);
      await tester.tapAt(const Offset(5, 5));
      await settle(tester);
      await tap(tester, 'Keep editing');
      phone.route = '/alarms';
      await phone.call('aura/navigation', 'routeWaiting');
      await settle(tester);
      await tap(tester, 'Keep editing');
      expect(field, findsOneWidget);
      await tap(tester, 'Save');
      final steps = await db.itemDao.subtasks(id).get();
      expect(steps.single.title, 'Pack the books');
      await closeApp(tester);
    });

    testWidgets('may not be empty', (tester) async {
      await open(tester, move, step: 'Pack');
      await tap(tester, 'Pack');
      await tester.enterText(field, ' ');
      await tap(tester, 'Save');
      expect(field, findsOneWidget);
      expect(find.text('Give it a name first'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('can be seen on a phone on its side', (tester) async {
      await open(tester, move, step: 'Pack', size: const Size(890, 411));
      await tap(tester, 'Pack');
      tester.view.viewInsets = const FakeViewPadding(bottom: 220 * 3);
      await settle(tester);
      final text = tester.getRect(field);
      final dialog = tester.getRect(find.descendant(
          of: find.byType(AlertDialog),
          matching: find.byType(SingleChildScrollView)));
      expect(text.top, greaterThanOrEqualTo(dialog.top - 1));
      expect(text.bottom, lessThanOrEqualTo(dialog.bottom + 1));
      expect(tester.getRect(find.text('Save')).bottom, lessThan(411 - 220));
      await closeApp(tester);
    });
  });

  testWidgets('a copy has the step that was typed but not added',
      (tester) async {
    final db = await open(
        tester, const ItemDraft(type: ItemType.task, title: 'Move house'));
    await tester.enterText(
        find.widgetWithText(TextField, 'Add a step'), 'Pack');
    await tap(tester, find.byTooltip('More'));
    await tap(tester, 'Duplicate');
    final all = await db.itemDao.getAllActive();
    final copy = all.singleWhere((i) => i.title.endsWith('(copy)'));
    expect(await db.itemDao.subtasks(copy.id).get(), hasLength(1));
    expect(await db.itemDao.subtasks(id).get(), hasLength(1));
    await closeApp(tester);
  });
}
