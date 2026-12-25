import 'package:aura/app.dart';
import 'package:aura/core/config/ai_settings.dart';
import 'package:aura/core/config/ai_providers.dart';
import 'package:aura/core/security/secret_store.dart';
import 'package:aura/database/app_database.dart';
import 'package:aura/features/capture/data/ai_client.dart';
import 'package:aura/features/capture/data/capture_reader.dart';
import 'package:aura/features/capture/domain/capture_action.dart';
import 'package:aura/features/capture/presentation/capture_controller.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

class _Reader implements CaptureReader {
  AiException? problem;
  AiSettings? tested;

  @override
  Future<void> test(AiSettings settings) async {
    tested = settings;
    if (problem case final p?) throw p;
  }

  @override
  Future<Understanding> read(String text,
          {required DateTime spokenAt,
          required List<String> workspaces,
          AiRequest? request}) =>
      throw UnimplementedError();
}

void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  Future<void> addNote(AppDatabase db) =>
      ItemService(db, onChanged: (_) async {})
          .create(const ItemDraft(type: ItemType.note, title: 'Keep me'));

  Future<AppDatabase> open(WidgetTester tester, {CaptureReader? reader}) async {
    final db = await openApp(tester, phone, const AuraApp(),
        fill: addNote,
        overrides: [
          if (reader != null) captureReaderProvider.overrideWithValue(reader),
        ]);
    await tap(tester, find.byTooltip('Settings'));
    return db;
  }

  testWidgets('export and import', (tester) async {
    final db = await open(tester);
    await tap(tester, 'Export a backup');
    expect(phone.savedText, contains('Keep me'));
    expect(find.text('Backup saved'), findsOneWidget);

    await db.wipeAllData();
    phone.fileToOpen = 'something else';
    await tap(tester, 'Import a backup');
    expect(find.text('This is not a backup of AURA.'), findsOneWidget);
    phone.fileToOpen = phone.savedText;
    await tap(tester, 'Import a backup');
    expect((await db.itemDao.getAllActive()).single.title, 'Keep me');
    await closeApp(tester);
  });

  testWidgets('delete everything asks, then removes it all', (tester) async {
    phone.orbIsOn = true;
    final db = await open(tester);
    await const SecretStore().writeApiKey('https://a.org', 'test-key');

    await tap(tester, 'Delete everything');
    await tap(tester, 'Cancel');
    expect(await db.itemDao.getAllActive(), hasLength(1));

    await tap(tester, 'Delete everything');
    await tester.runAsync(() async {
      await tester.tap(find.text('Delete everything').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Deleting everything'), findsOneWidget);
      // There is no way back now, and nothing else to do meanwhile.
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Deleting everything'), findsOneWidget);
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await settle(tester);
    expect(await db.itemDao.getAllActive(), isEmpty);
    expect(await const SecretStore().readApiKey('https://a.org'), isEmpty);
    expect(phone.orbIsOn, isFalse);
    expect(phone.alerts.isCleared, isTrue);
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getBool('onboarding_complete') ?? false, isFalse);
    expect(find.text('Say it, and AURA remembers'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a notification while everything is deleted does no harm',
      (tester) async {
    await open(tester);
    await tap(tester, 'Delete everything');
    await tester.runAsync(() async {
      await tester.tap(find.text('Delete everything').last);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      phone.route = '/';
      await phone.call('aura/navigation', 'routeWaiting');
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await tester.pump();
      }
    });
    await settle(tester);
    expect(
        find.text('Say it, and AURA remembers').hitTestable(), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the name is not lost by going back', (tester) async {
    await open(tester);
    await tap(tester, 'Name');
    await tester.enterText(find.byType(TextField).last, 'Sam');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await settle(tester);
    await tap(tester, 'Keep editing');
    await tap(tester, 'Save');
    expect(find.text('Sam'), findsOneWidget);

    // It may be left out.
    await tap(tester, 'Name');
    await tester.enterText(find.byType(TextField).last, '');
    await tap(tester, 'Save');
    expect(find.text('Sam'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a look at another AI service does not cost the key',
      (tester) async {
    await open(tester, reader: _Reader());
    await tap(tester, 'AI service');
    Future<void> choose(String label) async {
      await tap(tester, 'Service');
      await tap(tester, label);
    }

    String field(int i) =>
        tester.widget<TextField>(find.byType(TextField).at(i)).controller!.text;
    await tester.enterText(find.byType(TextField).last, 'key-of-first');
    await tester.pump();
    final first = AiProvider.all.first.label;
    await choose('Another service');
    await tester.enterText(find.byType(TextField).first, 'https://a.org/v1');
    await tester.enterText(find.byType(TextField).at(1), 'some-model');
    await choose(first);
    expect(
        tester.widget<TextField>(find.byType(TextField).last).controller!.text,
        'key-of-first');
    await choose('Another service');
    expect(field(0), 'https://a.org/v1');
    expect(field(1), 'some-model');
    expect(field(2), isEmpty, reason: 'the key of the other service');
    await closeApp(tester);
  });

  testWidgets('a look at another AI service is not a change', (tester) async {
    await open(tester, reader: _Reader());
    await tap(tester, 'AI service');
    for (final label in ['Another service', AiProvider.all.first.label]) {
      await tap(tester, 'Service');
      await tap(tester, label);
    }
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Discard your changes?'), findsNothing);
    expect(find.text('Save and test'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the result of the test is in sight', (tester) async {
    await open(tester,
        reader: _Reader()
          ..problem = const AiException(AiProblem.settings,
              'The service does not accept this key. Please check it.'));
    tester.view.physicalSize = const Size(320, 568) * 3;
    await settle(tester);
    await tap(tester, 'AI service');
    await tester.enterText(find.byType(TextField).last, 'test-key');
    await tap(tester, 'Save and test');
    expect(tester.getRect(find.textContaining('does not accept')).bottom,
        lessThanOrEqualTo(568));
    await closeApp(tester);
  });

  testWidgets('the floating button needs permission first', (tester) async {
    phone.orbIsAllowed = false;
    await open(tester);
    await tap(tester, 'Floating button');
    expect(find.text('Show over other apps?'), findsOneWidget);
    await tap(tester, 'Open settings');
    expect(phone.calls, contains('aura/orb openPermission'));
    expect(phone.orbIsOn, isFalse);

    // The user allows it and comes back.
    phone.orbIsAllowed = true;
    for (final state in [
      AppLifecycleState.inactive,
      AppLifecycleState.hidden,
      AppLifecycleState.inactive,
      AppLifecycleState.resumed,
    ]) {
      tester.binding.handleAppLifecycleStateChanged(state);
    }
    await settle(tester);
    expect(phone.orbIsOn, isTrue);
    await tap(tester, 'Floating button');
    expect(phone.orbIsOn, isFalse);
    await closeApp(tester);
  });

  testWidgets('an AI service is saved and tested', (tester) async {
    final reader = _Reader()
      ..problem = const AiException(AiProblem.settings, 'Wrong key.');
    await open(tester, reader: reader);
    await tap(tester, 'AI service');
    await tester.enterText(find.byType(TextField).last, ' test-key ');
    await tap(tester, 'Save and test');
    expect(find.textContaining('Wrong key.'), findsOneWidget);
    expect(reader.tested!.apiKey, 'test-key');

    reader.problem = null;
    await tap(tester, 'Save and test');
    expect(find.textContaining('It works.'), findsOneWidget);
    expect(find.textContaining('once you allow'), findsOneWidget,
        reason: 'the user has not agreed to processing');
    expect((await AiSettings.load()).apiKey, 'test-key');
    await closeApp(tester);
  });

  testWidgets('another service means another key', (tester) async {
    await open(tester, reader: _Reader());
    await tap(tester, 'AI service');
    await tester.enterText(find.byType(TextField).last, 'key-of-first');
    await tester.pump();
    await tap(tester, 'Service');
    await tap(tester, 'Another service');
    expect(find.text('key-of-first'), findsNothing);
    await tester.enterText(find.byType(TextField).first, 'http://a.org/v1');
    await tester.enterText(find.byType(TextField).at(1), 'some-model');
    await tap(tester, 'Save and test');
    expect(find.textContaining('https'), findsWidgets,
        reason: 'a key must not travel unencrypted');
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tap(tester, 'Discard');
    expect(find.text('Save and test'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('a key stays with its server when the address changes',
      (tester) async {
    final reader = _Reader();
    await open(tester, reader: reader);
    await tap(tester, 'AI service');
    await tap(tester, 'Service');
    await tap(tester, 'Another service');
    Finder field(int i) => find.byType(TextField).at(i);
    String key() => tester.widget<TextField>(field(2)).controller!.text;
    await tester.enterText(field(0), 'https://first.example/v1');
    await tester.enterText(field(1), 'some-model');
    await tester.enterText(field(2), 'first-key');
    await tap(tester, 'Save and test');
    expect(reader.tested!.apiKey, 'first-key');

    await tester.enterText(field(0), 'https://second.example/v1');
    await settle(tester);
    expect(key(), isEmpty);
    await tester.enterText(field(0), 'https://first.example/v2');
    await settle(tester);
    expect(key(), 'first-key');

    // A key that was typed for the new address is not taken away.
    await tester.enterText(field(0), 'https://second.exampl/v1');
    await settle(tester);
    await tester.enterText(field(2), 'second-key');
    await tester.enterText(field(0), 'https://second.example/v1');
    await settle(tester);
    expect(key(), 'second-key');
    await tap(tester, 'Save and test');
    expect(reader.tested!.apiKey, 'second-key');
    await closeApp(tester);
  });

  testWidgets('switching the summary off cancels it', (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      final day = DateTime.now().add(const Duration(days: 1));
      await ItemService(db, onChanged: (_) async {}).create(ItemDraft(
          type: ItemType.task,
          title: 'Tomorrow',
          time: DateTime(day.year, day.month, day.day, 20)));
    });
    bool hasSummary() =>
        phone.alerts.alerts.any((a) => '${a['kind']}'.contains('briefing'));
    expect(hasSummary(), isTrue);
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, 'Morning summary');
    expect(hasSummary(), isFalse);
    await closeApp(tester);
  });

  testWidgets('colour and appearance change at once', (tester) async {
    await open(tester);
    await tap(tester, 'Appearance');
    await tap(tester, 'Light');
    final page = tester.element(find.text('Appearance'));
    expect(Theme.of(page).brightness, Brightness.light);
    final before = Theme.of(page).colorScheme.primary;
    final semantics = tester.ensureSemantics();
    await tap(tester, find.bySemanticsLabel('Rose'));
    expect(Theme.of(page).colorScheme.primary, isNot(before));
    expect(phone.calls, contains('aura/orb setColor'));
    semantics.dispose();
    await closeApp(tester);
  });

  testWidgets('the privacy policy can be read without a connection',
      (tester) async {
    await openApp(tester, phone, const AuraApp());
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, 'Privacy policy');
    await tester.scrollUntilVisible(
        find.text('Microphone: Speaking to AURA'), 200,
        scrollable: find.byType(Scrollable).last);
    expect(find.textContaining('**'), findsNothing);
    expect(find.textContaining('|'), findsNothing);
    expect(find.text('Permission: Why'), findsNothing);
    await closeApp(tester);
  });
}
