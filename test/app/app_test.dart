import 'package:aura/app.dart';
import 'package:aura/features/capture/domain/capture_saver.dart';
import 'package:aura/features/capture/presentation/capture_controller.dart';
import 'package:aura/features/capture/presentation/capture_sheet.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/items.dart';
import '../helpers/run_app.dart';

/// Walks through the whole app as a user does.
void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  testWidgets('a task is typed, saved, done and undone', (tester) async {
    final db = await openApp(tester, phone, const AuraApp());
    expect(find.text('Nothing planned today'), findsOneWidget);

    await tap(tester, Icons.add);
    await tester.enterText(find.byType(TextField).first, 'Buy milk');
    await tap(tester, 'Save');
    expect(find.text('Buy milk'), findsOneWidget);
    expect(find.text('Without a date'), findsOneWidget);

    await tap(tester, find.bySemanticsLabel('Done: Buy milk'));
    expect((await db.itemDao.getAllActive()).single.status, 'completed');
    await tap(tester, 'Undo');
    expect((await db.itemDao.getAllActive()).single.status, 'pending');
    await closeApp(tester);
  });

  testWidgets('leaving a half-typed task asks first', (tester) async {
    final db = await openApp(tester, phone, const AuraApp());
    await tap(tester, Icons.add);
    await tester.enterText(find.byType(TextField).first, 'Half');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tap(tester, 'Keep editing');
    expect(find.text('Half'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tap(tester, 'Discard');
    expect(find.text('Nothing planned today'), findsOneWidget);
    expect(await db.itemDao.getAllActive(), isEmpty);
    await closeApp(tester);
  });

  testWidgets('speaking saves a task, and undo removes it', (tester) async {
    final db = await openApp(tester, phone, const AuraApp(), prefs: {
      'onboarding_complete': true,
      'CAPTURE_CONSENT_GIVEN': true,
    });
    await tap(tester, find.byTooltip('Tell AURA'));
    expect(find.text('Listening'), findsOneWidget);
    await phone.speak({
      'type': 'result',
      'session': phone.lastSession!,
      'text': 'Call the dentist every day at 10 am',
    });
    await settle(tester);

    final item = (await db.itemDao.getAllActive()).single;
    expect(item.title, 'Call the dentist');
    expect(item.storedTime!.hour, 10);
    expect(find.textContaining('Saved: Call the dentist'), findsOneWidget);
    await tap(tester, 'Undo');
    expect(await db.itemDao.getAllActive(), isEmpty);
    await closeApp(tester);
  });

  testWidgets('a capture that waited is saved with a message', (tester) async {
    final db = await openApp(tester, phone, const AuraApp(),
        fill: (db) => db.offlineQueueDao.add(
            id: 'w',
            text: 'Call the dentist every day at 10 am',
            spokenAt: DateTime.now()));

    expect(find.textContaining('Saved: Call the dentist'), findsOneWidget);
    await tap(tester, 'Undo');
    expect(await db.itemDao.getAllActive(), isEmpty);
    expect(find.text('Tap to check it'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the message about a capture says if no reminder will come',
      (tester) async {
    late BuildContext context;
    await tester.pumpWidget(MaterialApp(home: Builder(builder: (c) {
      context = c;
      return const SizedBox();
    })));
    final item = makeItem(
        title: 'Buy milk',
        time: DateTime.now().subtract(const Duration(minutes: 5)));
    String message(Set<int> reminders) => savedMessage(
        context, Saved(undo: null, item: item, reminders: reminders));
    expect(message(const {0}), endsWith('no reminder will come.'));
    expect(message(const {}), isNot(contains('reminder')));
  });

  testWidgets('without consent the microphone stays off', (tester) async {
    await openApp(tester, phone, const AuraApp());
    await tap(tester, find.byTooltip('Tell AURA'));
    expect(find.text('Speak to AURA?'), findsOneWidget);
    expect(phone.calls, isNot(contains('aura/speech start')));
    await tap(tester, 'Type instead');
    await tester.enterText(
        find.byType(TextField), 'Remember the milk every day at 9 am');
    await tester.pump();
    await tap(tester, 'Save');
    expect(find.textContaining('Saved'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a notification opens its item, and nothing else is opened',
      (tester) async {
    late String id;
    phone.route = '/onboarding';
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      id = (await ItemService(db, onChanged: (_) async {}).create(
              const ItemDraft(type: ItemType.task, title: 'From outside')))
          .id;
    });
    expect(find.text('Without a date'), findsOneWidget);

    phone.route = '/item/$id';
    await phone.call('aura/navigation', 'routeWaiting');
    await settle(tester);
    expect(find.text('Without a date'), findsNothing);
    expect(find.text('From outside'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Without a date'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('an alarm that has rung is off everywhere', (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      final yesterday = DateTime.now().subtract(const Duration(days: 1));
      await ItemService(db,
          onChanged: (_) async {},
          now: () =>
              yesterday.subtract(const Duration(hours: 1))).create(
          ItemDraft(type: ItemType.alarm, title: 'Wake up', time: yesterday));
    });
    await tap(tester, 'Alarms');
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tap(tester, 'Wake up');
    expect(tester.widget<Switch>(find.byType(Switch)).value, isFalse);
    await tap(tester, find.byType(Switch));
    expect(tester.widget<Switch>(find.byType(Switch)).value, isTrue);
    await closeApp(tester);
  });

  testWidgets('a day that is not done after all says when it is next',
      (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      final items = ItemService(db, onChanged: (_) async {});
      final today = DateTime.now();
      final read = await items.create(ItemDraft(
          type: ItemType.task,
          title: 'Read',
          time: today,
          allDay: true,
          recurrence: Recurrence.daily));
      await items.complete(read.id);
      await items.complete(read.id,
          occurrence: DateTime(today.year, today.month, today.day + 1));
    });
    await tap(tester, find.byType(Checkbox));
    expect(find.textContaining('Later days are done, so the next time is'),
        findsOneWidget);
    await tap(tester, 'Undo');
    expect(tester.widget<Checkbox>(find.byType(Checkbox)).value, isTrue);
    await closeApp(tester);
  });

  testWidgets('back leads from a tab to Home', (tester) async {
    await openApp(tester, phone, const AuraApp());
    await tap(tester, 'Notes');
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Nothing planned today'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the first start can be finished without agreeing to anything',
      (tester) async {
    await openApp(tester, phone, const AuraApp(), prefs: {});
    await tester.enterText(find.byType(TextField), 'Asha Rao');
    await tap(tester, 'Continue');
    await tap(tester, 'Continue');
    await tap(tester, 'Not now');
    expect(find.textContaining('Asha'), findsOneWidget);
    expect(find.textContaining('Rao'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the microphone is asked for right after its explanation',
      (tester) async {
    var asked = 0;
    await openApp(tester, phone, const AuraApp(), prefs: {}, overrides: [
      microphoneProvider.overrideWithValue(() async {
        asked++;
        return false;
      }),
    ]);
    await tap(tester, 'Continue');
    await tap(tester, 'Continue');
    expect(asked, 0);
    await tap(tester, 'Agree and start');
    expect(asked, 1);
    expect(find.text('Nothing planned today'), findsOneWidget);
    await closeApp(tester);
  });
}
