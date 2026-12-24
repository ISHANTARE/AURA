import 'dart:ui' show channelBuffers;

import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aura/core/providers/providers.dart';
import 'package:aura/features/capture/domain/entities/capture_state.dart';
import 'package:aura/features/capture/presentation/providers/capture_provider.dart';
import 'package:aura/features/capture/presentation/screens/floating_capture_overlay_screen.dart';
import 'package:aura/features/capture/presentation/widgets/voice_capture_overlay.dart';
import 'package:aura/features/settings/presentation/screens/privacy_policy_screen.dart';

import '../helpers/fonts.dart';

/// MainActivity builds this screen in a hidden, pre-warmed engine on every
/// launch, so building it must never open the microphone. Only the native
/// capture activity knows when the sheet is really on screen, and it says so
/// over `aura/capture_activity`.
void main() {
  late List<String> speechCalls;

  /// Uses the buffer the engine itself delivers messages through, so that one
  /// sent before the screen exists waits for its handler as it does on a phone.
  void sendFromActivity(String method) {
    channelBuffers.push(
      'aura/capture_activity',
      const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
      (_) {},
    );
  }

  Future<void> pumpFrames(WidgetTester tester) async {
    for (var i = 0; i < 6; i++) {
      await tester.pump(const Duration(milliseconds: 50));
      // Stream cancellations finish outside the test's fake clock.
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    }
  }

  Future<void> buildScreen(WidgetTester tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    await tester.pumpWidget(ProviderScope(
      overrides: [databaseProvider.overrideWithValue(db)],
      child: const MaterialApp(home: FloatingCaptureOverlayScreen()),
    ));
    await pumpFrames(tester);
  }

  /// Disposes the screen and lets its timers run out.
  Future<void> closeScreen(WidgetTester tester) async {
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 5));
  }

  CaptureStatus statusOf(WidgetTester tester) => ProviderScope.containerOf(
          tester.element(find.byType(FloatingCaptureOverlayScreen)))
      .read(captureProvider)
      .status;

  setUpAll(() => driftRuntimeOptions.dontWarnAboutMultipleDatabases = true);

  setUp(() {
    holdBackDownloadedFonts();
    SharedPreferences.setMockInitialValues({'VOICE_CONSENT_GIVEN': true});
    speechCalls = [];

    final messenger =
        TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(const MethodChannel('aura/speech'),
        (call) async {
      speechCalls.add(call.method);
      return true;
    });
    messenger.setMockMethodCallHandler(
        const MethodChannel('dev.fluttercommunity.plus/connectivity'),
        (call) async => ['wifi']);
    messenger.setMockMethodCallHandler(
        const MethodChannel('aura/overlay'), (call) async => true);
    for (final name in [
      'aura/speech/partial',
      'aura/speech/audioLevel',
      'dev.fluttercommunity.plus/connectivity_status',
    ]) {
      messenger.setMockMethodCallHandler(
          MethodChannel(name), (call) async => null);
    }
  });

  testWidgets('does not listen when it is built out of sight', (tester) async {
    await buildScreen(tester);

    expect(speechCalls, isNot(contains('startListening')));
    expect(statusOf(tester), CaptureStatus.idle);
    await closeScreen(tester);
  });

  testWidgets('listens once the capture activity is on screen',
      (tester) async {
    await buildScreen(tester);

    sendFromActivity('restartCapture');
    await pumpFrames(tester);

    expect(speechCalls.where((c) => c == 'startListening'), hasLength(1));
    expect(statusOf(tester), CaptureStatus.listening);
    await closeScreen(tester);
  });

  testWidgets('listens when the activity was on screen before Dart was ready',
      (tester) async {
    sendFromActivity('restartCapture');
    await buildScreen(tester);

    expect(speechCalls.where((c) => c == 'startListening'), hasLength(1));
    await closeScreen(tester);
  });

  testWidgets('stops listening when the activity leaves the screen',
      (tester) async {
    await buildScreen(tester);
    sendFromActivity('restartCapture');
    await pumpFrames(tester);
    speechCalls.clear();

    sendFromActivity('captureHidden');
    await pumpFrames(tester);

    expect(speechCalls, contains('cancelListening'));
    expect(statusOf(tester), CaptureStatus.idle);
    await closeScreen(tester);
  });

  testWidgets('does not listen if the activity leaves while it is starting',
      (tester) async {
    await buildScreen(tester);

    sendFromActivity('restartCapture');
    sendFromActivity('captureHidden');
    await pumpFrames(tester);

    expect(speechCalls, isNot(contains('startListening')));
    expect(statusOf(tester), CaptureStatus.idle);
    await closeScreen(tester);
  });

  testWidgets('stops listening when the in-app sheet is dismissed',
      (tester) async {
    final db = AppDatabase.forTesting(NativeDatabase.memory());
    Widget app(Widget body) => ProviderScope(
          overrides: [databaseProvider.overrideWithValue(db)],
          child: MaterialApp(home: Scaffold(body: body)),
        );
    await tester.pumpWidget(app(const VoiceCaptureOverlay()));
    await pumpFrames(tester);
    expect(speechCalls, contains('startListening'));
    speechCalls.clear();

    await tester.pumpWidget(app(const SizedBox()));
    await pumpFrames(tester);

    expect(speechCalls, contains('cancelListening'));
    await closeScreen(tester);
  });

  testWidgets('shows the capture sheet again after the policy was left open',
      (tester) async {
    SharedPreferences.setMockInitialValues({});
    await buildScreen(tester);
    sendFromActivity('restartCapture');
    await pumpFrames(tester);
    await tester.tap(find.text('Privacy policy'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(find.byType(PrivacyPolicyScreen), findsOneWidget);

    sendFromActivity('captureHidden');
    await pumpFrames(tester);
    await tester.pump(const Duration(seconds: 1));

    expect(find.byType(PrivacyPolicyScreen), findsNothing);
    await closeScreen(tester);
  });

  testWidgets('keeps typed text when the activity leaves the screen',
      (tester) async {
    await buildScreen(tester);
    sendFromActivity('restartCapture');
    await pumpFrames(tester);
    final container = ProviderScope.containerOf(
        tester.element(find.byType(FloatingCaptureOverlayScreen)));
    await container.read(captureProvider.notifier).switchToTextInput();
    container.read(captureProvider.notifier).updateTypedTranscript('buy milk');

    sendFromActivity('captureHidden');
    await pumpFrames(tester);

    expect(container.read(captureProvider).transcript, 'buy milk');
    expect(statusOf(tester), CaptureStatus.textInput);
    await closeScreen(tester);
  });
}
