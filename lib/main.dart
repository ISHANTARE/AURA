import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'app.dart';
import 'core/security/secret_store.dart';
import 'features/reminders/data/services/notification_service.dart';
import 'features/reminders/domain/services/notification_actions.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  // Startup watchdog (REL-04) guards against hanging async services on cold launch
  try {
    await Future.any([
      Future.wait([
        const SecretStore().migrateLegacyKey(),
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
