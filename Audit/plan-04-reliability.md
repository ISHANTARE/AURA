# Implementation Plan 04 — Reliability & Stability

<!-- Maps to findings: REL-01 through REL-07 -->
<!-- Estimated effort: 5 days -->

---

## Task REL-T1: Fix Beta API Key Distribution
**Priority: CRITICAL | Effort: 4h | Owner: Flutter + Product**

Choose one of the following strategies:

### Option A — Bundled Key at Build Time (Recommended for beta)
```bash
# Build script that bundles a limited-quota test key
flutter build apk --release \
  --dart-define=LLM_API_KEY=<beta-test-key> \
  --dart-define=LLM_BASE_URL=https://generativelanguage.googleapis.com/v1beta/openai/
```
- Create a Gemini API key with quota limits (e.g., 100 requests/day) specifically for beta.
- Beta testers get AI working out of the box without any setup.
- For production, users must add their own key.

### Option B — Mandatory Onboarding Step (Recommended for production)
1. In `OnboardingScreen` step 3 (AI Engine setup), detect if no key is configured:
   ```dart
   final key = await ref.read(secretStoreProvider).read('gemini_api_key');
   final hasKey = key != null && key.isNotEmpty;
   ```
2. If no key, replace "Skip" button with:
   ```dart
   FilledButton(
     onPressed: _skipWithWarning,
     child: const Text('Skip — Limited AI mode'),
   )
   ```
   Where `_skipWithWarning` shows:
   ```dart
   showDialog(/* "Voice capture will use offline mode. Add a key in Settings > AI Engine at any time." */);
   ```
3. After skipping, add a persistent `MaterialBanner` on `HomeScreen`:
   ```dart
   MaterialBanner(
     content: Text('AI not configured. Tap to add your Gemini API key.'),
     actions: [
       TextButton(onPressed: () => context.push('/settings'), child: Text('Configure')),
       TextButton(onPressed: _dismiss, child: Text('Dismiss')),
     ],
   )
   ```

### Definition of Done
- [ ] Beta APK works with AI out of the box (Option A), OR
- [ ] Users who skip API key setup see a clear explanation (Option B)
- [ ] No user can mistake offline mode for a broken app

---

## Task REL-T2: Add Firebase Crashlytics
**Priority: HIGH | Effort: 1 day | Owner: Flutter + Firebase**

### Steps
1. Create a Firebase project at `console.firebase.google.com`.
2. Register the Android app with package name `com.aura.aura`.
3. Download `google-services.json` → place in `android/app/`.
4. Add dependencies to `pubspec.yaml`:
   ```yaml
   dependencies:
     firebase_core: ^3.x
     firebase_crashlytics: ^4.x
   ```
5. Add to `android/build.gradle`:
   ```groovy
   classpath 'com.google.gms:google-services:4.4.0'
   ```
6. Add to `android/app/build.gradle.kts`:
   ```kotlin
   id("com.google.gms.google-services")
   id("com.google.firebase.crashlytics")
   ```
7. Update `main.dart`:
   ```dart
   await Firebase.initializeApp(
     options: DefaultFirebaseOptions.currentPlatform,
   );
   FlutterError.onError = (errorDetails) {
     FirebaseCrashlytics.instance.recordFlutterFatalError(errorDetails);
   };
   PlatformDispatcher.instance.onError = (error, stack) {
     FirebaseCrashlytics.instance.recordError(error, stack, fatal: true);
     return true;
   };
   ```
8. Add non-fatal logging at all `PlatformException` catch sites in platform channels.

### Definition of Done
- [ ] Crashlytics initialized in main.dart
- [ ] Test crash appears in Firebase Console (call `FirebaseCrashlytics.instance.crash()` in debug)
- [ ] Non-fatal platform exceptions logged

---

## Task REL-T3: Fix Pending Background Actions Queue
**Priority: MEDIUM | Effort: 3h | Owner: Flutter**

**File:** `lib/app.dart` — `_processPendingBackgroundActions()` and `notificationTapBackground`

### Steps
1. Update the background handler write (in `notificationTapBackground`):
   ```dart
   @pragma('vm:entry-point')
   Future<void> notificationTapBackground(NotificationResponse response) async {
     final prefs = await SharedPreferences.getInstance();
     final payload = '${response.actionId}:${response.payload}';
     final existing = prefs.getStringList('pending_bg_actions') ?? [];
     existing.add(payload);
     await prefs.setStringList('pending_bg_actions', existing);
   }
   ```
2. Update the consumer in `_processPendingBackgroundActions()`:
   ```dart
   Future<void> _processPendingBackgroundActions() async {
     final prefs = await SharedPreferences.getInstance();
     final actions = prefs.getStringList('pending_bg_actions') ?? [];
     if (actions.isEmpty) return;
     await prefs.remove('pending_bg_actions'); // Clear before processing
     for (final action in actions) {
       try {
         await _dispatchBackgroundAction(action);
       } catch (e, s) {
         debugPrint('Failed to process background action: $action — $e');
       }
     }
   }
   ```
3. Update tests in `test/features/capture/offline_queue_processor_test.dart` to cover the multi-action scenario.

### Definition of Done
- [ ] Multiple concurrent notification actions all processed on resume
- [ ] Unit test added for multi-action scenario
- [ ] Old `pending_bg_action` (single string) key migrated to `pending_bg_actions` (list)

---

## Task REL-T4: Add Startup Watchdog
**Priority: MEDIUM | Effort: 2h | Owner: Flutter**

**File:** `lib/main.dart`

### Steps
1. Extract startup logic to a named function:
   ```dart
   Future<void> _initializeApp() async {
     await dotenv.load(fileName: '.env').catchError((_) {});
     await SecretStore().migrateLegacyKey();
     tz.initializeTimeZones();
     final localTz = await FlutterTimezone.getLocalTimezone();
     tz.setLocalLocation(tz.getLocation(localTz));
     await NotificationService().initialize();
     await NotificationService().requestPermissions();
   }
   ```
2. Wrap with a timeout:
   ```dart
   void main() async {
     WidgetsFlutterBinding.ensureInitialized();
     try {
       await _initializeApp().timeout(
         const Duration(seconds: 15),
         onTimeout: () => throw TimeoutException('App startup timed out after 15s'),
       );
     } catch (e) {
       // Log to Crashlytics if available, then run app with error state
       runApp(StartupErrorApp(message: e.toString()));
       return;
     }
     runApp(const ProviderScope(child: AuraApp()));
   }
   ```
3. Create `lib/startup_error_app.dart` — a minimal `MaterialApp` showing the error with a "Retry" button.

### Definition of Done
- [ ] Startup has a 15-second timeout
- [ ] Timeout shows `StartupErrorApp` instead of blank white screen
- [ ] `StartupErrorApp` has a "Retry" button that calls `main()` again

---

## Task REL-T5: Fix ForegroundServiceStartNotAllowedException Handling
**Priority: MEDIUM | Effort: 3h | Owner: Android/Kotlin**

**File:** `android/app/src/main/kotlin/com/aura/aura/AuraBootReceiver.kt`

### Steps
1. Add WorkManager dependency to `android/app/build.gradle.kts`:
   ```kotlin
   implementation("androidx.work:work-runtime-ktx:2.9.0")
   ```
2. Update `AuraBootReceiver.onReceive()`:
   ```kotlin
   override fun onReceive(context: Context, intent: Intent) {
       if (intent.action != Intent.ACTION_BOOT_COMPLETED &&
           intent.action != "android.intent.action.QUICKBOOT_POWERON") return
   
       val prefs = context.getSharedPreferences("FlutterSharedPreferences", Context.MODE_PRIVATE)
       if (!prefs.getBoolean("flutter.orb_enabled", false)) return
   
       val overlayIntent = Intent(context, AuraOverlayService::class.java)
       try {
           ContextCompat.startForegroundService(context, overlayIntent)
       } catch (e: Exception) {
           // ForegroundServiceStartNotAllowedException on API 31+
           // Defer to WorkManager instead
           val req = OneTimeWorkRequestBuilder<OrbRestartWorker>()
               .setInitialDelay(5, TimeUnit.SECONDS)
               .build()
           WorkManager.getInstance(context).enqueue(req)
       }
   }
   ```
3. Create `OrbRestartWorker.kt`:
   ```kotlin
   class OrbRestartWorker(ctx: Context, params: WorkerParameters) :
       CoroutineWorker(ctx, params) {
       override suspend fun doWork(): Result {
           val intent = Intent(applicationContext, AuraOverlayService::class.java)
           ContextCompat.startForegroundService(applicationContext, intent)
           return Result.success()
       }
   }
   ```

### Definition of Done
- [ ] Boot receiver catches `Exception` on service start
- [ ] `OrbRestartWorker` starts the overlay service as fallback
- [ ] WorkManager dependency added
- [ ] Tested on API 31+ device after `adb shell reboot`
