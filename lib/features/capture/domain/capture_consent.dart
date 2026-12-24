import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether the user agreed to have their words processed outside AURA.
///
/// Without it the microphone stays off and no text goes to an AI provider.
class CaptureConsent {
  static const String _key = 'CAPTURE_CONSENT_GIVEN';

  /// What the user agrees to. Keep in step with PRIVACY_POLICY.md. If it ever
  /// covers more than today, use a new [_key] so that everyone is asked again.
  static const String disclosure =
      'When you speak, AURA records your voice and passes it to the speech '
      'service of your phone, which may send it over the internet to turn it '
      'into text.\n\n'
      'If you add an AI key, AURA sends your words to the AI provider you '
      'chose, to turn them into tasks and reminders: what you say or type to '
      'AURA, and what you share when you tap “Fill in with AI”. Your '
      'workspace names and the current time go with them. Some providers may '
      'use this to improve their products.\n\n'
      'Without your yes, the microphone stays off and AURA reads what you '
      'type on this phone only. You can change this in Settings.';

  static Future<bool> isGiven() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      // The answer may have been given in another of the app's engines.
      await prefs.reload();
    } catch (e) {
      debugPrint('CaptureConsent: using cached answer: $e');
    }
    return prefs.getBool(_key) ?? false;
  }

  static Future<void> set(bool given) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, given);
  }
}
