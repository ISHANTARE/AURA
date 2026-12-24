import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aura/core/config/ai_providers.dart';
import 'package:aura/core/providers/providers.dart';
import 'package:aura/core/services/voice_consent.dart';
import 'package:aura/features/settings/presentation/screens/privacy_policy_screen.dart';
import 'package:aura/features/settings/presentation/screens/settings_screen.dart';

import '../helpers/fonts.dart';

void main() {
  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(holdBackDownloadedFonts);

  Future<void> openSettings(
      WidgetTester tester, Map<String, Object> saved) async {
    SharedPreferences.setMockInitialValues(saved);
    final messenger = tester.binding.defaultBinaryMessenger;
    for (final name in [
      'plugins.it_nomads.com/flutter_secure_storage',
      'aura/overlay',
      'flutter.baseflow.com/permissions/methods',
    ]) {
      messenger.setMockMethodCallHandler(
          MethodChannel(name), (call) async => null);
    }
    tester.view
      ..physicalSize = const Size(2400, 9000)
      ..devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const MaterialApp(home: SettingsScreen()),
    ));
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
    }
  }

  /// Disposes the screen and lets its database streams finish closing.
  Future<void> closeSettings(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  testWidgets('shows the replacement for a retired model', (tester) async {
    await openSettings(tester, {
      'LLM_PROVIDER_PRESET': 'Google Gemini (Recommended)',
      'LLM_BASE_URL':
          'https://generativelanguage.googleapis.com/v1beta/openai/',
      'LLM_MODEL': 'gemini-2.0-flash',
    });

    expect(find.widgetWithText(TextField, AiProvider.gemini.defaultModel),
        findsOneWidget);
    expect(find.textContaining('gemini-2.0'), findsNothing);
    expect(find.textContaining('Gemini 2.0'), findsNothing);
    await closeSettings(tester);
  });

  testWidgets('consent to voice and AI processing can be withdrawn',
      (tester) async {
    await openSettings(tester, {'VOICE_CONSENT_GIVEN': true});

    await tester.tap(find.widgetWithText(SwitchListTile, 'Voice and AI'));
    await tester.pumpAndSettle();

    expect(await VoiceConsent.isGiven(), isFalse);
    await closeSettings(tester);
  });

  testWidgets('switching voice and AI on shows the full explanation first',
      (tester) async {
    await openSettings(tester, {});
    final toggle = find.widgetWithText(SwitchListTile, 'Voice and AI');

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    expect(find.text(VoiceConsent.disclosure), findsOneWidget);
    await tester.tap(find.text('Not now'));
    await tester.pumpAndSettle();
    expect(await VoiceConsent.isGiven(), isFalse);
    expect(tester.widget<SwitchListTile>(toggle).value, isFalse);

    await tester.tap(toggle);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Agree'));
    await tester.pumpAndSettle();
    expect(await VoiceConsent.isGiven(), isTrue);
    expect(tester.widget<SwitchListTile>(toggle).value, isTrue);
    await closeSettings(tester);
  });

  testWidgets('links to the privacy policy', (tester) async {
    await openSettings(tester, {});

    await tester.tap(find.widgetWithText(ListTile, 'Privacy policy'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(PrivacyPolicyScreen), findsOneWidget);
    await closeSettings(tester);
  });

  testWidgets('picking a provider fills in its address and default model',
      (tester) async {
    await openSettings(tester, {});
    final groq = AiProvider.byId('Groq Cloud')!;

    await tester.tap(find.text(AiProvider.gemini.label));
    await tester.pumpAndSettle();
    await tester.tap(find.text(groq.label).last);
    await tester.pumpAndSettle();

    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('LLM_BASE_URL'), groq.baseUrl);
    expect(prefs.getString('LLM_MODEL'), groq.defaultModel);
    for (final model in groq.models) {
      expect(find.widgetWithText(ChoiceChip, model), findsOneWidget);
    }
    await closeSettings(tester);
  });
}
