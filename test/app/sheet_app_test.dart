import 'dart:io';

import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/share/data/image_text.dart';
import 'package:aura/features/share/data/page_title.dart';
import 'package:aura/features/share/presentation/share_screen.dart';
import 'package:aura/sheet_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

class _NoText implements ImageText {
  @override
  Future<String> read(String path) async => 'Bill\nTotal 42';
}

class _Title implements PageTitle {
  @override
  Future<String?> of(Uri link) async => 'Red shoes';
  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// The two small apps that open over other apps.
void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  group('capture sheet', () {
    const app = SheetApp(home: CaptureOverlay());
    const agreed = {'VOICE_CONSENT_GIVEN': true};
    Future<void> hear(String text) => phone
        .speak({'type': 'result', 'session': phone.lastSession!, 'text': text});

    testWidgets('listens at once, saves, and can undo', (tester) async {
      final db = await openApp(tester, phone, app, prefs: agreed);
      expect(find.text('Listening'), findsOneWidget);
      await hear('Buy milk tomorrow at 17:00');
      await settle(tester);
      expect(find.textContaining('Saved: Buy milk'), findsOneWidget);
      expect(await db.itemDao.getAllActive(), hasLength(1));

      await tap(tester, 'Undo');
      expect(await db.itemDao.getAllActive(), isEmpty);
      expect(phone.calls.last, 'aura/capture close',
          reason: 'the microphone must stay off');
      await closeApp(tester);
    });

    testWidgets('starts afresh the next time', (tester) async {
      await openApp(tester, phone, app, prefs: agreed);
      await hear('Buy milk tomorrow at 17:00');
      await settle(tester);
      await tap(tester, 'Close');

      final first = phone.lastSession;
      phone.lastSession = null;
      await phone.call('aura/capture', 'opened');
      await settle(tester);
      expect(find.text('Listening'), findsOneWidget);
      expect(phone.lastSession, isNotNull, reason: 'was $first');
      await closeApp(tester);
    });

    testWidgets('keeps half-typed words when the user comes back',
        (tester) async {
      await openApp(tester, phone, app, prefs: agreed);
      await tap(tester, 'Type instead');
      await tester.enterText(find.byType(TextField), 'Half a thou');
      await phone.call('aura/capture', 'opened');
      await settle(tester);
      expect(find.text('Half a thou'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('turns the microphone off behind another app', (tester) async {
      await openApp(tester, phone, app, prefs: agreed);
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(phone.calls, contains('aura/speech cancel'));
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(find.byType(TextField), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('a tap beside the sheet closes it', (tester) async {
      await openApp(tester, phone, app, prefs: agreed);
      await tester.tapAt(const Offset(200, 60));
      await settle(tester);
      expect(phone.calls.last, 'aura/capture close');
      expect(phone.calls, contains('aura/speech cancel'));
      await closeApp(tester);
    });

    testWidgets('keeps unsaved words when it is closed', (tester) async {
      final db = await openApp(tester, phone, app, prefs: agreed);
      await tap(tester, 'Type instead');
      await tester.enterText(find.byType(TextField), 'Half a thought');
      await tester.tapAt(const Offset(200, 60));
      await settle(tester);
      expect(phone.calls.last, 'aura/capture close');
      expect((await db.offlineQueueDao.waiting().get()).single.content,
          'Half a thought');
      await closeApp(tester);
    });
  });

  group('sharing', () {
    const app = SheetApp(
      home: ShareScreen(),
    );

    testWidgets('a link becomes a note with the title of the page',
        (tester) async {
      phone.shared = {'text': 'https://shop.example/1'};
      final db = await openApp(tester, phone, app, prefs: {}, overrides: [
        pageTitleProvider.overrideWithValue(_Title()),
      ]);
      expect(find.text('Red shoes'), findsOneWidget);
      await tap(tester, 'Save');
      final item = (await db.itemDao.getAllActive()).single;
      expect(item.type, ItemType.note);
      expect(item.title, 'Red shoes');
      expect(item.notes, 'https://shop.example/1');
      expect(phone.calls.last, 'aura/share close');
      await closeApp(tester);
    });

    testWidgets('what the user typed is not replaced', (tester) async {
      phone.shared = {'text': 'One line\nand more'};
      final db = await openApp(tester, phone, app, prefs: {});
      expect(find.text('One line'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Mine');
      await tap(tester, 'Task');
      await tap(tester, 'Save');
      final item = (await db.itemDao.getAllActive()).single;
      expect(item.title, 'Mine');
      expect(item.type, ItemType.task);
      expect(item.notes, 'One line\nand more');
      await closeApp(tester);
    });

    testWidgets('leaving asks first if something was changed', (tester) async {
      phone.shared = {'text': 'One line'};
      await openApp(tester, phone, app, prefs: {});
      await tester.enterText(find.byType(TextField).first, 'Mine');
      await tester.pump();
      await tester.binding.handlePopRoute();
      await settle(tester);
      expect(phone.calls, isNot(contains('aura/share close')));
      await tap(tester, 'Keep editing');
      expect(find.text('Mine'), findsOneWidget);
      await tap(tester, find.byTooltip('Discard'));
      await tap(tester, find.widgetWithText(FilledButton, 'Discard'));
      expect(phone.calls.last, 'aura/share close');
      await closeApp(tester);
    });

    testWidgets('leaving is simple if nothing was changed', (tester) async {
      phone.shared = {'text': 'One line'};
      await openApp(tester, phone, app, prefs: {});
      await tap(tester, find.byTooltip('Discard'));
      expect(phone.calls.last, 'aura/share close');
      await closeApp(tester);
    });

    testWidgets('a long first line is not cut inside an emoji', (tester) async {
      phone.shared = {'text': '${'a' * 76}👍🏽 and much more text'};
      final db = await openApp(tester, phone, app, prefs: {});
      await tap(tester, 'Save');
      expect(
          (await db.itemDao.getAllActive()).single.title, '${'a' * 76}👍🏽…');
      await closeApp(tester);
    });

    testWidgets('a picture is kept with its text', (tester) async {
      phone.shared = {
        'files': [
          {'path': '/nowhere', 'name': 'bill.jpg', 'mimeType': 'image/jpeg'},
        ],
        'skipped': 2,
      };
      final db = await openApp(tester, phone, app, prefs: {}, overrides: [
        imageTextProvider.overrideWithValue(_NoText()),
      ]);
      expect(find.text('Bill'), findsOneWidget);
      expect(find.text('bill.jpg'), findsOneWidget);
      expect(find.textContaining('2 files are not included'), findsOneWidget);

      // The file is gone, so nothing may be saved, and the user can try again.
      await tester.runAsync(() async {
        await tester.tap(find.text('Save'));
        await Future<void>.delayed(const Duration(milliseconds: 300));
      });
      await settle(tester);
      expect(tester.takeException(), isNotNull);
      expect(find.textContaining('did not work'), findsOneWidget);
      expect(await db.itemDao.getAllActive(), isEmpty);
      expect(phone.calls, isNot(contains('aura/share close')));
      expect(File('/nowhere').existsSync(), isFalse);
      await closeApp(tester);
    });

    testWidgets('nothing usable is said plainly, and nothing is saved',
        (tester) async {
      final db = await openApp(tester, phone, app, prefs: {});
      expect(find.text('This could not be read'), findsOneWidget);
      await tap(tester, 'Close');
      expect(await db.itemDao.getAllActive(), isEmpty);
      await closeApp(tester);
    });
  });
}
