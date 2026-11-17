# Part 04 — Reliability & Stability Findings

<!-- Audit scope: background execution, crash recovery, error handling, memory -->

---

## Finding REL-01 — No .env File for Beta Distribution
**Severity: CRITICAL (Release Blocker)**

When a tester installs the APK without prior setup, `main.dart` calls `await dotenv.load(fileName: '.env')` which silently fails (no throw). The app then has no `GEMINI_API_KEY`, so every voice capture falls through to `LocalIntentParser` without any indication to the user that the AI is not configured.

**The user sees:** A partial offline parser with no explanation that AI is not working.

**Impact:** Beta testers will believe AURA's AI is broken or very limited, as they can't create tasks via natural language properly.

**Required Fix:** One of the following:
1. **Preferred for beta:** Bundle a working API key via `--dart-define=LLM_API_KEY=...` at build time so testers don't need to configure anything.
2. **Preferred for production:** Add a first-run check in `OnboardingScreen` that detects `SecretStore.read('gemini_api_key') == null` and makes the AI setup step mandatory (not skippable).
3. Show a prominent `SnackBar` or banner: *"No AI key configured. Voice capture uses offline mode. Go to Settings > AI Engine to add your API key."*

---

## Finding REL-02 — No Crash Reporting or Analytics
**Severity: HIGH**

There is no `firebase_crashlytics`, `sentry_flutter`, or any crash/error reporting SDK in `pubspec.yaml`. Any crash experienced by a beta tester produces:
- A device-local crash log (accessible only if the tester knows to share logcat)
- No notification to the developer

**Impact:** Critical crashes in production will be invisible. The only feedback channel is users manually reporting problems.

**Required Fix:** Add one of:
- `firebase_crashlytics: ^4.x` (recommended — integrates with Flutter)
- `sentry_flutter: ^8.x` (alternative, GDPR-friendly)

Minimal integration:
```dart
// main.dart
FlutterError.onError = FirebaseCrashlytics.instance.recordFlutterFatalError;
PlatformDispatcher.instance.onError = (error, stack) {
  FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
  return true;
};
```

---

## Finding REL-03 — Single Pending Background Action (Race Risk)
**Severity: MEDIUM**

Background notification actions (`MARK_DONE`, `SNOOZE_30M`) write to `SharedPreferences['pending_bg_action']` as a single string. If the user taps two different notification actions while the app is backgrounded, the second write overwrites the first. When the app resumes, only the last action is processed.

**Scenario:** User swipes `MARK_DONE` on Task A notification, then immediately `SNOOZE_30M` on Task B. Task A is never marked done.

**Required Fix:** Change the pending action storage to a queue (JSON array):
```dart
// Write
final existing = prefs.getStringList('pending_bg_actions') ?? [];
existing.add('MARK_DONE:item:<uuid>');
await prefs.setStringList('pending_bg_actions', existing);

// Read in _onAppActive
final actions = prefs.getStringList('pending_bg_actions') ?? [];
await prefs.remove('pending_bg_actions');
for (final action in actions) { await _dispatch(action); }
```

---

## Finding REL-04 — No Startup Watchdog / Timeout
**Severity: MEDIUM**

The cold start sequence in `main.dart` performs 5 sequential async operations before `runApp()`. If any step hangs (e.g., `FlutterTimezone.getLocalTimezone()` on a device with a misconfigured timezone database, or `NotificationService().initialize()` on a device with a notification framework bug), the app shows a blank screen indefinitely with no timeout or error recovery.

**Required Fix:**
```dart
await Future.any([
  _initializeApp(),
  Future.delayed(const Duration(seconds: 10), () => throw TimeoutException('Startup timed out')),
]).catchError((e) {
  // Log and show error screen instead of blank white screen
  runApp(StartupErrorApp(error: e.toString()));
});
```

---

## Finding REL-05 — ForegroundServiceStartNotAllowedException Not Fully Handled
**Severity: MEDIUM**

The boot receiver architecture doc mentions guarding against `ForegroundServiceStartNotAllowedException` on Android 12+ (API 31+). This exception is thrown when attempting to start a foreground service from a background context (boot receiver executes in background). However, the code relies on `ContextCompat.startForegroundService()` which does NOT suppress this exception — it requires an explicit try/catch or the use of `WorkManager` for deferred boot-time work.

**Impact:** On some Android 12+ devices with aggressive battery optimization, the orb service may fail to restart after boot, silently.

**Required Fix:** Wrap the boot-time service start in a try/catch:
```kotlin
try {
    ContextCompat.startForegroundService(context, overlayIntent)
} catch (e: ForegroundServiceStartNotAllowedException) {
    // Schedule with WorkManager as fallback
    val req = OneTimeWorkRequestBuilder<OrbRestartWorker>()
        .setInitialDelay(5, TimeUnit.SECONDS).build()
    WorkManager.getInstance(context).enqueue(req)
}
```

---

## Finding REL-06 — Offline Queue Dead Letter Scenario
**Severity: MEDIUM**

`OfflineQueueProcessor` retries failed captures up to `maxAttempts = 5`. After 5 failures, the item is dropped (or posted as a "destructive intent review" notification for delete operations). For non-destructive intents (`create_task`, `add_note`), if all 5 retries fail, the captured voice command is silently discarded.

**Impact:** User speaks a task while offline. Phone stays offline for an extended period. After 5 retries fail (e.g., due to an auth error), the task is permanently lost with no user notification.

**Required Fix:** When a non-destructive offline queue item exceeds `maxAttempts`:
1. Post a notification: *"AURA could not sync a captured task: '<title>'. Tap to review."*
2. Do NOT delete the item from the queue — move it to a `dead_letter` state.
3. Allow the user to manually retry or dismiss from a new "Pending Sync" section in Settings.

---

## Finding REL-07 — No Memory Leak Detection
**Severity: LOW**

There is no `flutter_memory_info` integration, DevTools memory snapshot baseline, or leak detection test. The dual-engine architecture (two additional prewarmed FlutterEngines in RAM from app launch) adds ~50-100MB of RAM overhead. On low-end Android 8 devices (the minimum supported), this may cause the OS to kill the app.

**Required Fix:**
- Profile the app on a low-RAM device (2GB RAM, API 26) using `flutter run --profile` and Android Studio Memory Profiler.
- Set a memory budget target (e.g., total PSS < 250MB with all features active).
- Consider lazy engine initialization for `share_engine_id` (only prewarm when the share shortcut is actually configured).
