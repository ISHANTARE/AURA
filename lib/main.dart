import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/security/secret_store.dart';
import 'core/services/notification_service.dart';
import 'features/reminders/domain/services/notification_actions.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Load environment variables from .env file (dev convenience only;
  // production builds carry no .env and use defaults / user settings).
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // If .env is missing, app runs using fallback or defaults
  }

  // Startup watchdog (REL-04) guards against hanging async services on cold launch
  try {
    await Future.any([
      Future.wait([
        SecretStore().migrateLegacyKey(),
        NotificationService().initialize(onAction: onNotificationAction),
      ]),
      Future.delayed(const Duration(seconds: 8)),
    ]);
  } catch (e) {
    debugPrint('Startup initialization watchdog: $e');
  }

  // Defer permission request to post-frame so the plugin context is fully
  // bound - prevents NullPointerException on Android 16 cold launch.
  WidgetsBinding.instance.addPostFrameCallback((_) async {
    try {
      await NotificationService().requestPermissions();
    } catch (e) {
      debugPrint('Notification permissions deferred: $e');
    }
  });

  runApp(
    // ProviderScope is the root of Riverpod state management
    const ProviderScope(
      child: AuraApp(),
    ),
  );
}
