import 'package:aura/features/reminders/data/alerts_channel.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

/// Stands in for the Android side of the alerts.
class FakeAlerts {
  /// What Android would hold now.
  List<Map<Object?, Object?>> alerts = [];

  /// The items whose notifications were removed by the last call.
  Set<Object?> closed = {};

  /// Notification buttons that were pressed.
  List<Map<String, Object?>> actions = [];

  Map<String, bool> status = {
    'notifications': true,
    'exactAlarms': true,
    'fullScreen': true,
    'unrestrictedBattery': true,
    'background': true,
  };

  /// Set to pretend that the phone has moved to another time zone.
  Duration? zoneShift;

  /// How long Android needs to take over a plan.
  Duration delay = Duration.zero;

  /// Set to make the list of pressed buttons impossible to read.
  bool failsToTellActions = false;

  /// Everything was removed, shown notifications too.
  bool isCleared = false;

  /// Settings pages that were opened.
  final List<Object?> opened = [];

  void install() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(AlertsChannel.channel, _handle);
  }

  Future<Object?> _handle(MethodCall call) async {
    switch (call.method) {
      case 'replaceAll':
        if (delay > Duration.zero) await Future<void>.delayed(delay);
        final args = call.arguments as Map<Object?, Object?>;
        alerts = (args['alerts']! as List).cast();
        closed = (args['closed']! as List).toSet();
      case 'clear':
        alerts = [];
        actions = [];
        isCleared = true;
      case 'pendingActions':
        if (failsToTellActions) throw PlatformException(code: 'broken');
        return actions;
      case 'confirmActions':
        final ids = (call.arguments as List).toSet();
        actions = actions.where((a) => !ids.contains(a['id'])).toList();
      case 'status':
        return status;
      case 'openSettings':
        opened.add(call.arguments);
      case 'followTimeZone':
        final shift = zoneShift;
        if (shift == null) return null;
        return {
          'zone': 'Test/Zone',
          'times': [
            for (final ms in call.arguments as List)
              (ms as int) + shift.inMilliseconds,
          ],
        };
      case 'confirmTimeZone':
        expect(call.arguments, 'Test/Zone');
        zoneShift = null;
    }
    return null;
  }
}
