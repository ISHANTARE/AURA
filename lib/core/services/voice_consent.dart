import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Whether the user agreed to have speech processed outside AURA.
///
/// Without it the microphone stays off and no text goes to an AI provider.
class VoiceConsent {
  static const String _key = 'VOICE_CONSENT_GIVEN';

  /// What the user agrees to. Keep in step with PRIVACY_POLICY.md. If it ever
  /// covers more than today, use a new [_key] so that everyone is asked again.
  static const String disclosure =
      'When you start a voice capture, AURA records your voice and passes it '
      "to your phone's speech service, which may send it over the internet to "
      'turn it into text.\n\n'
      'If you have added an AI key, AURA then sends that text, your workspace '
      'names and the current time to the AI provider you chose, to turn it '
      'into tasks and reminders. Some providers may use it to improve their '
      'products.\n\n'
      'You can type instead, and change your mind in Settings.';

  static Future<bool> isGiven() async {
    final prefs = await SharedPreferences.getInstance();
    try {
      // The answer may have been given in another of the app's engines.
      await prefs.reload();
    } catch (e) {
      debugPrint('VoiceConsent: using cached answer: $e');
    }
    return prefs.getBool(_key) ?? false;
  }

  static Future<void> set(bool given) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_key, given);
  }
}
