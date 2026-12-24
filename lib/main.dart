import 'dart:async';
import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/providers.dart';
import 'core/security/secret_store.dart';
import 'core/settings/app_settings.dart';
import 'features/reminders/data/alerts_channel.dart';
import 'features/share/presentation/share_screen.dart';
import 'sheet_app.dart';

/// Android starts one of these four, each in an engine of its own.
Future<void> main() async {
  await _run(const AuraApp());
  await const SecretStore().migrateLegacyKey();
}

/// The capture sheet over other apps.
@pragma('vm:entry-point')
Future<void> captureMain() => _run(const SheetApp(home: CaptureOverlay()));

/// The page behind "Share to AURA".
@pragma('vm:entry-point')
Future<void> shareMain() => _run(const SheetApp(home: ShareScreen()));

/// Saves the buttons pressed on notifications and plans the next alerts, while
/// the app is closed. There is no screen.
@pragma('vm:entry-point')
Future<void> backgroundMain() async {
  WidgetsFlutterBinding.ensureInitialized();
  _catchErrors();
  final container = ProviderContainer(overrides: [await _loadPrefs()]);
  try {
    final alerts = container.read(alertSyncProvider);
    await alerts.followTimeZone();
    await alerts.applyActions(container.read(itemServiceProvider));
    await alerts.run();
  } finally {
    await container.read(databaseProvider).close();
    await AlertsChannel.channel.invokeMethod('backgroundDone');
  }
}

Future<void> _run(Widget app) async {
  WidgetsFlutterBinding.ensureInitialized();
  _catchErrors();
  runApp(ProviderScope(overrides: [await _loadPrefs()], child: app));
}

Future<Override> _loadPrefs() async =>
    prefsProvider.overrideWithValue(await SharedPreferences.getInstance());

/// Errors that nothing else handled go to the log, and the app goes on.
/// Nothing is sent anywhere.
void _catchErrors() {
  PlatformDispatcher.instance.onError = (error, stack) {
    FlutterError.reportError(
        FlutterErrorDetails(exception: error, stack: stack, library: 'AURA'));
    return true;
  };
}
