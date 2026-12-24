import 'dart:io';

import 'package:aura/features/capture/data/ai_client.dart';
import 'package:aura/features/capture/data/capture_reader.dart';
import 'package:aura/features/capture/domain/capture_action.dart';
import 'package:aura/features/capture/presentation/capture_controller.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/share/data/image_text.dart';
import 'package:aura/features/share/data/page_title.dart';
import 'package:aura/features/share/presentation/share_screen.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:aura/sheet_app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

class _NoText implements ImageText {
  @override
  Future<String> read(String path) async => 'Bill\nTotal 42';
}

class _Reader implements CaptureReader {
  _Reader([this.delay = Duration.zero]);

  final Duration delay;

  @override
  Future<Understanding> read(String text,
          {required DateTime spokenAt,
          required List<String> workspaces,
          AiRequest? request}) =>
      Future.delayed(
          delay,
          () => const Understanding(
              CreateItem(ItemDraft(type: ItemType.task, title: 'Pay the bill')),
              isSure: true));
  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

class _Title implements PageTitle {
  _Title([this.delay = Duration.zero]);

  final Duration delay;

  @override
  Future<String?> of(Uri link) => Future.delayed(delay, () => 'Red shoes');
  @override
  Never noSuchMethod(Invocation invocation) => throw UnimplementedError();
}

/// The two small apps that open over other apps.
void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  group('capture sheet', () {
    const app = SheetApp(home: CaptureOverlay());
    const agreed = {'CAPTURE_CONSENT_GIVEN': true};
    Future<void> hear(String text) => phone
        .speak({'type': 'result', 'session': phone.lastSession!, 'text': text});

    testWidgets('listens at once, saves, and can undo', (tester) async {
      final db = await openApp(tester, phone, app, prefs: agreed);
      expect(find.text('Listening'), findsOneWidget);
      await hear('Buy milk every day at 17:00');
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
      await hear('Buy milk every day at 17:00');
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

    testWidgets('does not mix old words into the next capture', (tester) async {
      phone.isOnline = false;
      final db = await openApp(tester, phone, app, prefs: {
        ...agreed,
        'LLM_BASE_URL': 'http://127.0.0.1:11434/v1',
      });
      await hear('kal doodh lana');
      await settle(tester);
      expect(find.text('Kept for later'), findsOneWidget);
      // The user leaves without "Close" and presses the button again.
      await phone.call('aura/capture', 'opened');
      await settle(tester);
      await hear('Buy bread every day at 18:00');
      await settle(tester);
      expect((await db.itemDao.getAllActive()).single.title, 'Buy bread');
      await closeApp(tester);
    });

    testWidgets('asks before corrections are lost', (tester) async {
      final db = await openApp(tester, phone, app, prefs: agreed);
      await hear('Buy milk at 6 or 7');
      await settle(tester);
      expect(find.text('Is this right?'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Buy oat milk');
      await tester.pump();
      await tester.tapAt(const Offset(200, 20));
      await settle(tester);
      expect(phone.calls, isNot(contains('aura/capture close')));
      await tap(tester, 'Keep editing');
      expect(find.text('Buy oat milk'), findsOneWidget);
      await tap(tester, 'Save');
      expect((await db.itemDao.getAllActive()).single.title, 'Buy oat milk');
      await closeApp(tester);
    });

    testWidgets('what was saved fits with large text', (tester) async {
      await openApp(tester, phone, app,
          prefs: agreed, size: const Size(320, 320), textScale: 2);
      await hear(
          'Remember to bring the big blue umbrella and the passports every day '
          'at 17:00');
      await settle(tester);
      expect(find.textContaining('Saved:'), findsOneWidget);
      await tap(tester, 'Close');
      expect(phone.calls.last, 'aura/capture close');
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

    testWidgets('keeps typed words when only the microphone is refused',
        (tester) async {
      await openApp(tester, phone, app);
      await tap(tester, 'Type instead');
      await tester.enterText(find.byType(TextField), 'Half a thought');
      await tap(tester, 'Speak');
      expect(find.text('Speak to AURA?'), findsOneWidget);
      await tap(tester, 'Type instead');
      expect(find.text('Half a thought'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('does not flash the keyboard before it listens',
        (tester) async {
      await openApp(tester, phone, app, prefs: agreed);
      expect(tester.testTextInput.log.map((c) => c.method),
          isNot(contains('TextInput.show')));
      await closeApp(tester);
    });

    testWidgets('words are safe if Android ends the app in the background',
        (tester) async {
      final db = await openApp(tester, phone, app, prefs: agreed);
      await tap(tester, 'Type instead');
      await tester.enterText(find.byType(TextField), 'Half a thought');
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect((await db.offlineQueueDao.waiting().get()).single.content,
          'Half a thought');
      for (final state in [
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await settle(tester);
      expect(await db.offlineQueueDao.waiting().get(), isEmpty,
          reason: 'the user is back and can go on');
      expect(find.text('Half a thought'), findsOneWidget);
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

    testWidgets('shows that it is still looking for the title', (tester) async {
      phone.shared = {'text': 'https://shop.example/1'};
      await openApp(tester, phone, app, prefs: {}, overrides: [
        pageTitleProvider.overrideWithValue(_Title(const Duration(seconds: 3))),
      ]);
      expect(find.byType(LinearProgressIndicator), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(find.text('Red shoes'), findsOneWidget);
      expect(find.byType(LinearProgressIndicator), findsNothing);
      await closeApp(tester);
    });

    testWidgets('what the AI filled in can be taken back', (tester) async {
      phone.shared = {'text': 'You owe us 42'};
      await openApp(tester, phone, app, prefs: {
        'CAPTURE_CONSENT_GIVEN': true,
        'LLM_BASE_URL': 'http://127.0.0.1:11434/v1',
      }, overrides: [
        captureReaderProvider.overrideWithValue(_Reader()),
      ]);
      await tester.enterText(find.byType(TextField).first, 'Mine');
      await tap(tester, 'Fill in with AI');
      expect(find.text('Pay the bill'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await settle(tester);
      expect(find.text('Mine'), findsOneWidget);
      expect(find.text('Pay the bill'), findsNothing);
      await closeApp(tester);
    });

    testWidgets('the AI keeps what the user chose', (tester) async {
      phone.shared = {'text': 'You owe us 42'};
      final db = await openApp(tester, phone, app, prefs: {
        'CAPTURE_CONSENT_GIVEN': true,
        'LLM_BASE_URL': 'http://127.0.0.1:11434/v1',
      }, fill: (db) async {
        await WorkspaceService(db, ItemService(db, onChanged: (_) async {}))
            .create('Money');
      }, overrides: [
        captureReaderProvider
            .overrideWithValue(_Reader(const Duration(seconds: 3))),
      ]);
      await tap(tester, 'Workspace');
      await tap(tester, 'Money');
      await tap(tester, 'Fill in with AI');
      // Nothing can be changed that the answer would overwrite.
      await tester.tap(find.text('Event'), warnIfMissed: false);
      await tester.pump(const Duration(seconds: 3));
      await settle(tester);
      expect(find.text('Pay the bill'), findsOneWidget);
      expect(find.text('Money'), findsOneWidget);
      await tap(tester, 'Save');
      final item = (await db.itemDao.getAllActive()).single;
      expect(item.type, ItemType.task);
      expect(item.workspaceId, isNotNull);
      await closeApp(tester);
    });

    testWidgets('a note without a title gets its first line', (tester) async {
      phone.shared = {'text': 'First line\nand more'};
      final db = await openApp(tester, phone, app, prefs: {});
      await tester.enterText(find.byType(TextField).first, '');
      await tap(tester, 'Save');
      expect((await db.itemDao.getAllActive()).single.title, 'First line');
      await closeApp(tester);
    });

    testWidgets('a task without a title is not saved', (tester) async {
      phone.shared = {'text': 'First line\nand more'};
      final db = await openApp(tester, phone, app, prefs: {});
      await tap(tester, 'Task');
      await tester.enterText(find.byType(TextField).first, '');
      await tap(tester, 'Save');
      expect(find.text('Give it a name first'), findsOneWidget);
      expect(await db.itemDao.getAllActive(), isEmpty);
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
