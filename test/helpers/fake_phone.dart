import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_alerts.dart';

/// Stands in for everything on the phone that the whole app talks to.
class FakePhone {
  final alerts = FakeAlerts();

  /// Every other call, such as "aura/orb turnOn".
  final calls = <String>[];

  bool isOnline = true;
  bool orbIsAllowed = true;
  bool orbIsOn = false;
  bool microphoneIsAllowed = true;
  bool soundsFail = false;

  /// What the file dialogs return.
  String? fileToOpen;
  String? savedText;

  /// What another app shared.
  Map<String, Object?> shared = {};

  /// The page of AURA in the settings of the phone was opened.
  bool openedAppSettings = false;

  /// The number of the last recording.
  int? lastSession;

  /// The screen that a notification asked for.
  String? route;

  TestDefaultBinaryMessenger get _messenger =>
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  void install({Map<String, Object> prefs = const {}}) {
    alerts.install();
    SharedPreferences.setMockInitialValues(prefs);
    FlutterSecureStorage.setMockInitialValues({});
    _answer('dev.fluttercommunity.plus/connectivity',
        (_) => [isOnline ? 'wifi' : 'none']);
    _answer('dev.fluttercommunity.plus/connectivity_status', (_) => null);
    _answer(
        'flutter.baseflow.com/permissions/methods',
        (call) => switch (call.method) {
              'checkPermissionStatus' => microphoneIsAllowed ? 1 : 0,
              'openAppSettings' => openedAppSettings = true,
              'requestPermissions' => {
                  for (final p in call.arguments as List)
                    p: microphoneIsAllowed ? 1 : 4,
                },
              _ => null,
            });
    _answer('aura/navigation', (_) {
      final waiting = route;
      route = null;
      return waiting;
    });
    _answer(
        'aura/orb',
        (call) => switch (call.method) {
              'isAllowed' => orbIsAllowed,
              'isOn' => orbIsOn,
              'turnOn' => orbIsOn = orbIsAllowed,
              'turnOff' => orbIsOn = false,
              _ => null,
            });
    _answer(
        'aura/sounds',
        (call) => call.method == 'title'
            ? 'Morning'
            : soundsFail
                ? throw PlatformException(code: 'none')
                : null);
    _answer(
        'aura/files',
        (call) => switch (call.method) {
              'saveText' => () {
                  savedText = (call.arguments as Map)['text'] as String;
                  return true;
                }(),
              'openText' => fileToOpen,
              _ => true,
            });
    _answer('aura/speech', (call) {
      if (call.method == 'start') {
        lastSession = (call.arguments as Map)['session'] as int;
      }
      return true;
    });
    _answer('aura/speech/events', (_) => null);
    _answer('aura/share', (call) => call.method == 'content' ? shared : null);
    _answer('aura/capture', (_) => null);
    final folder = Directory.systemTemp.createTempSync('aura_test');
    addTearDown(() => folder.deleteSync(recursive: true));
    _answer('plugins.flutter.io/path_provider', (_) => folder.path);
  }

  void _answer(String channel, Object? Function(MethodCall) answer) =>
      _messenger.setMockMethodCallHandler(MethodChannel(channel), (call) async {
        if (channel.startsWith('aura/')) calls.add('$channel ${call.method}');
        return answer(call);
      });

  /// The speech service reports something.
  Future<void> speak(Map<String, Object> event) =>
      _messenger.handlePlatformMessage('aura/speech/events',
          const StandardMethodCodec().encodeSuccessEnvelope(event), (_) {});

  /// Android calls a function of the app.
  Future<void> call(String channel, String method) =>
      _messenger.handlePlatformMessage(
          channel,
          const StandardMethodCodec().encodeMethodCall(MethodCall(method)),
          (_) {});
}
