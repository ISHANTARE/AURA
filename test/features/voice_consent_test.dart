import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aura/core/providers/providers.dart';
import 'package:aura/core/services/permission_rationale_service.dart';
import 'package:aura/core/services/voice_consent.dart';
import 'package:aura/features/capture/domain/entities/capture_state.dart';
import 'package:aura/features/capture/presentation/providers/capture_provider.dart';
import 'package:aura/features/capture/presentation/widgets/voice_capture_overlay.dart';

import '../helpers/fonts.dart';

/// Google Play requires a clear yes, on a screen of its own and right before
/// the microphone request, because speech can reach third parties.
void main() {
  /// Speech and permission calls, in the order they reached the phone.
  late List<String> calls;

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  });

  setUp(() {
    holdBackDownloadedFonts();
    SharedPreferences.setMockInitialValues({});
    calls = [];
    final messenger =
        TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('aura/speech'),
        (call) async {
      calls.add(call.method);
      return true;
    });
    messenger.setMockMethodCallHandler(
        const MethodChannel('flutter.baseflow.com/permissions/methods'),
        (call) async {
      calls.add(call.method);
      const microphone = 7, denied = 0, granted = 1;
      return call.method == 'requestPermissions'
          ? {microphone: granted}
          : denied;
    });
    messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (call) async => ['wifi']);
    for (final name in [
      'aura/speech/partial',
      'aura/speech/audioLevel',
      'dev.fluttercommunity.plus/connectivity_status',
    ]) {
      messenger.setMockMethodCallHandler(
          MethodChannel(name), (call) async => null);
    }
  });

  Future<void> pumpFrames(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
  }

  Future<void> openSheet(WidgetTester tester) async {
    tester.view
      ..physicalSize = const Size(1200, 2400)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const MaterialApp(home: Scaffold(body: VoiceCaptureOverlay())),
    ));
    await pumpFrames(tester);
  }

  Future<void> closeSheet(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  CaptureStatus statusOf(WidgetTester tester) => ProviderScope.containerOf(
          tester.element(find.byType(VoiceCaptureOverlay)))
      .read(captureProvider)
      .status;

  testWidgets('the first capture asks before touching the microphone',
      (tester) async {
    await openSheet(tester);

    expect(find.textContaining("phone's speech service"), findsOneWidget);
    expect(find.textContaining('AI provider'), findsOneWidget);
    expect(calls, isNot(contains('startListening')));
    expect(await VoiceConsent.isGiven(), isFalse);
    await closeSheet(tester);
  });

  testWidgets('both answers can be reached on a small phone', (tester) async {
    await openSheet(tester);
    // The placeholder font is about twice as wide as the real one, so this
    // also stands for large text.
    tester.view.physicalSize = const Size(360, 640);
    await tester.pump();

    expect(find.text('Agree').hitTestable(), findsOneWidget);
    expect(find.text('Not now').hitTestable(), findsOneWidget);
    await closeSheet(tester);
  });

  testWidgets('Agree asks Android for the microphone, then listens',
      (tester) async {
    await openSheet(tester);
    await tester.tap(find.text('Agree'));
    await pumpFrames(tester);

    expect(await VoiceConsent.isGiven(), isTrue);
    expect(calls, containsAllInOrder(['requestPermissions', 'startListening']));
    expect(statusOf(tester), CaptureStatus.listening);
    await closeSheet(tester);
  });

  testWidgets('Not now leaves typing available and stores no consent',
      (tester) async {
    await openSheet(tester);
    await tester.tap(find.text('Not now'));
    await pumpFrames(tester);

    expect(statusOf(tester), CaptureStatus.textInput);
    expect(find.byType(TextField), findsOneWidget);
    expect(calls, isNot(contains('startListening')));
    expect(await VoiceConsent.isGiven(), isFalse);
    await closeSheet(tester);
  });

  testWidgets('someone who agreed before is not asked again', (tester) async {
    await VoiceConsent.set(true);
    await openSheet(tester);

    expect(find.text('Agree'), findsNothing);
    expect(calls, contains('startListening'));
    await closeSheet(tester);
  });

  group('microphone button in onboarding', () {
    Future<void> press(WidgetTester tester) async {
      await tester.pumpWidget(MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () =>
                PermissionRationaleService.requestMicrophoneWithRationale(
                    context),
            child: const Text('Microphone'),
          ),
        ),
      ));
      await tester.tap(find.text('Microphone'));
      await tester.pumpAndSettle();
    }

    testWidgets('explains where speech goes and asks before the permission',
        (tester) async {
      await press(tester);

      expect(find.textContaining("phone's speech service"), findsOneWidget);
      expect(find.textContaining('on-device'), findsNothing);
      expect(calls, isNot(contains('requestPermissions')));

      await tester.tap(find.text('Agree'));
      await tester.pumpAndSettle();
      expect(await VoiceConsent.isGiven(), isTrue);
      expect(calls, contains('requestPermissions'));
    });

    testWidgets('dismissing the explanation is not consent', (tester) async {
      await press(tester);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();

      expect(await VoiceConsent.isGiven(), isFalse);
      expect(calls, isNot(contains('requestPermissions')));
    });
  });
}
