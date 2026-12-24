import 'package:flutter/material.dart';
import 'package:permission_handler/permission_handler.dart';

import 'voice_consent.dart';

/// Service providing user-friendly rationale dialogs before requesting runtime permissions.
class PermissionRationaleService {
  /// Explain where speech goes and ask for consent, unless already given.
  ///
  /// Only "Agree" counts as consent. Closing the dialog does not.
  static Future<bool> ensureVoiceConsent(BuildContext context) async {
    if (await VoiceConsent.isGiven()) return true;
    if (!context.mounted) return false;

    final agreed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Before you speak'),
        content: const SingleChildScrollView(
          child: Text(VoiceConsent.disclosure),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Not now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Agree'),
          ),
        ],
      ),
    );
    if (agreed != true) return false;
    await VoiceConsent.set(true);
    return true;
  }

  /// Ask for consent to voice processing, then request the microphone.
  static Future<bool> requestMicrophoneWithRationale(BuildContext context) async {
    if (!await ensureVoiceConsent(context)) return false;

    final status = await Permission.microphone.status;
    if (status.isGranted) return true;
    if (!context.mounted) return false;

    if (status.isPermanentlyDenied) {
      await _showOpenSettingsDialog(
        context,
        'Microphone Permission Required',
        'Microphone access is permanently disabled. Please enable it in App Settings to use voice capture.',
      );
      return false;
    }

    final result = await Permission.microphone.request();
    return result.isGranted;
  }

  /// Request notification permission with rationale dialog.
  static Future<bool> requestNotificationWithRationale(BuildContext context) async {
    final status = await Permission.notification.status;
    if (status.isGranted) return true;

    if (!context.mounted) return false;

    if (status.isDenied) {
      final proceed = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Notification Permission Needed'),
          content: const Text(
            'AURA requires notification access to deliver your reminders, task alerts, and morning briefings on time.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text('Skip'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text('Allow'),
            ),
          ],
        ),
      );

      if (proceed != true) return false;
      final result = await Permission.notification.request();
      return result.isGranted;
    }

    if (status.isPermanentlyDenied) {
      await _showOpenSettingsDialog(
        context,
        'Notification Permission Required',
        'Notifications are disabled. Please enable them in App Settings to receive your reminders.',
      );
      return false;
    }

    final result = await Permission.notification.request();
    return result.isGranted;
  }

  /// Request system alert window (floating orb overlay) with rationale dialog.
  static Future<bool> requestOverlayWithRationale(BuildContext context) async {
    final status = await Permission.systemAlertWindow.status;
    if (status.isGranted) return true;

    if (!context.mounted) return false;

    final proceed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Display Over Other Apps'),
        content: const Text(
          'The floating AURA Orb allows one-tap voice capture from any screen or app.\n\n'
          'Granting this permission enables the system-wide floating assistant.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Not Now'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Open Settings'),
          ),
        ],
      ),
    );

    if (proceed != true) return false;
    final result = await Permission.systemAlertWindow.request();
    return result.isGranted;
  }

  static Future<void> _showOpenSettingsDialog(
    BuildContext context,
    String title,
    String message,
  ) async {
    if (!context.mounted) return;
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: Text(message),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              openAppSettings();
            },
            child: const Text('Settings'),
          ),
        ],
      ),
    );
  }
}

