import 'package:flutter/material.dart' show ThemeMode;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../features/reminders/domain/alert_sync.dart';
import '../theme/accent.dart';

/// Loaded before the first frame, so that no screen has to wait for it.
final prefsProvider = Provider<SharedPreferences>(
    (ref) => throw StateError('Override prefsProvider in main.'));

final settingsProvider =
    NotifierProvider<SettingsNotifier, AppSettings>(SettingsNotifier.new);

/// What the user chose in Settings. The AI service has its own class,
/// `AiSettings`, and the consent is in `CaptureConsent`.
class AppSettings {
  const AppSettings({
    required this.onboardingDone,
    required this.userName,
    required this.accent,
    required this.themeMode,
    required this.voiceLocale,
    required this.defaultReminder,
    required this.briefing,
    required this.briefingHour,
    required this.nudges,
  });

  final bool onboardingDone;
  final String userName;
  final Accent accent;
  final ThemeMode themeMode;

  /// The language for speech, such as "en-IN". Null for the phone's language.
  final String? voiceLocale;

  /// Minutes before the time at which new items remind.
  final int defaultReminder;
  final bool briefing;
  final int briefingHour;
  final bool nudges;
}

class SettingsNotifier extends Notifier<AppSettings> {
  static const _onboarding = 'onboarding_complete';
  static const _userName = 'USER_NAME';
  static const _accent = 'THEME_ACCENT';
  static const _themeMode = 'THEME_MODE';
  static const _voiceLocale = 'VOICE_LOCALE';
  static const _defaultReminder = 'DEFAULT_REMINDER_MINUTES';

  SharedPreferences get _prefs => ref.read(prefsProvider);

  @override
  AppSettings build() {
    final prefs = ref.watch(prefsProvider);
    final mode = prefs.getString(_themeMode);
    return AppSettings(
      onboardingDone: prefs.getBool(_onboarding) ?? false,
      userName: prefs.getString(_userName) ?? '',
      accent: Accent.byLabel(prefs.getString(_accent)),
      themeMode: ThemeMode.values.where((m) => m.name == mode).firstOrNull ??
          ThemeMode.dark,
      // Older versions stored nothing as an empty text.
      voiceLocale: switch (prefs.getString(_voiceLocale)?.trim()) {
        null || '' => null,
        final locale => locale,
      },
      defaultReminder: prefs.getInt(_defaultReminder) ?? 0,
      briefing: prefs.getBool(AlertSync.keyBriefing) ?? true,
      briefingHour: prefs.getInt(AlertSync.keyBriefingHour) ?? 7,
      nudges: prefs.getBool(AlertSync.keyNudges) ?? true,
    );
  }

  Future<void> _set(String key, Object? value) async {
    switch (value) {
      case null:
        await _prefs.remove(key);
      case final bool v:
        await _prefs.setBool(key, v);
      case final int v:
        await _prefs.setInt(key, v);
      default:
        await _prefs.setString(key, '$value');
    }
    ref.invalidateSelf();
  }

  Future<void> finishOnboarding() => _set(_onboarding, true);
  Future<void> setUserName(String name) => _set(_userName, name.trim());
  Future<void> setAccent(Accent accent) => _set(_accent, accent.label);
  Future<void> setThemeMode(ThemeMode mode) => _set(_themeMode, mode.name);
  Future<void> setVoiceLocale(String? tag) => _set(_voiceLocale, tag);
  Future<void> setDefaultReminder(int minutes) =>
      _set(_defaultReminder, minutes);
  Future<void> setBriefing(bool on) => _set(AlertSync.keyBriefing, on);
  Future<void> setBriefingHour(int hour) =>
      _set(AlertSync.keyBriefingHour, hour);
  Future<void> setNudges(bool on) => _set(AlertSync.keyNudges, on);

  /// Back to how the app was installed.
  Future<void> clear() async {
    await _prefs.clear();
    ref.invalidateSelf();
  }
}
