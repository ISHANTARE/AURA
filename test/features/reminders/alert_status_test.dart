import 'package:aura/features/reminders/presentation/alert_status.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/fake_alerts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Taps "Allow". [answer] is what Android's own question returns, as the
  /// plugin counts it. [asked] is whether Android really showed it.
  Future<bool> opensSettings({
    required int answer,
    required bool asked,
    required bool isOnAfterwards,
  }) async {
    final alerts = FakeAlerts()..install();
    alerts.status['notifications'] = isOnAfterwards;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
            const MethodChannel('flutter.baseflow.com/permissions/methods'),
            (call) async => switch (call.method) {
                  'checkPermissionStatus' => answer,
                  'requestPermissions' => {
                      for (final p in call.arguments as List) p: answer,
                    },
                  'shouldShowRequestPermissionRationale' => asked,
                  _ => null,
                });
    final container = ProviderContainer();
    addTearDown(container.dispose);
    await container.read(alertStatusProvider.notifier).allowNotifications();
    return alerts.opened.isNotEmpty;
  }

  const denied = 0, granted = 1, never = 4;

  test('"Allow" leads to the settings whenever Android asks nothing', () async {
    // Only one kind of notification is switched off.
    expect(
        await opensSettings(
            answer: granted, asked: false, isOnAfterwards: false),
        isTrue);
    // Refused for good, or an older Android that never asks.
    expect(
        await opensSettings(answer: never, asked: false, isOnAfterwards: false),
        isTrue);
    expect(
        await opensSettings(
            answer: denied, asked: false, isOnAfterwards: false),
        isTrue);
  });

  test('"Allow" stays here after a clear answer', () async {
    expect(
        await opensSettings(
            answer: granted, asked: false, isOnAfterwards: true),
        isFalse);
    expect(
        await opensSettings(answer: denied, asked: true, isOnAfterwards: false),
        isFalse);
  });
}
