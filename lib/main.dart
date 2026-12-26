import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'app.dart';
import 'core/log.dart';
import 'core/providers.dart';
import 'core/security/secret_store.dart';
import 'core/settings/app_settings.dart';
import 'features/reminders/data/alerts_channel.dart';
import 'features/share/presentation/share_screen.dart';
import 'sheet_app.dart';

/// Android starts one of these four, each in an engine of its own.
Future<void> main() async {
  LicenseRegistry.addLicense(_fontLicences);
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
    await container
        .read(alertSyncProvider)
        .catchUp(container.read(itemServiceProvider));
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

/// Those of packages are found by themselves, but the fonts are files of ours.
Stream<LicenseEntry> _fontLicences() async* {
  for (final (name, file) in const [
    ('Inter', 'Inter-OFL.txt'),
    ('Lucide', 'Lucide-LICENSE.txt'),
  ]) {
    yield LicenseEntryWithLineBreaks(
        [name], await rootBundle.loadString('assets/fonts/$file'));
  }
}

Future<Override> _loadPrefs() async =>
    prefsProvider.overrideWithValue(await SharedPreferences.getInstance());

/// Errors that nothing else handled go to the log, and the app goes on.
/// Nothing is sent anywhere.
void _catchErrors() {
  if (kReleaseMode) {
    // Flutter would write the whole error, which can hold what the user wrote.
    FlutterError.onError =
        (details) => logFailure('Something went wrong', details.exception);
  }
  PlatformDispatcher.instance.onError = (error, stack) {
    logFailure('Something went wrong', error, stack);
    return true;
  };
}
