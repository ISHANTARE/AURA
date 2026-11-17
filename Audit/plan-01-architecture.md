# Implementation Plan 01 — Architecture & Code Quality

<!-- Maps to findings: AQ-01 through AQ-08 -->
<!-- Estimated effort: 5 days -->

---

## Task AQ-T1: Fix Release Build Signing Configuration
**Priority: CRITICAL | Effort: 2h | Owner: Android/DevOps**

### Steps
1. **Generate production keystore** (outside the repo):
   ```bash
   keytool -genkey -v \
     -keystore ~/.keystores/aura-release.jks \
     -alias aura \
     -keyalg RSA \
     -keysize 4096 \
     -validity 10000
   ```
2. **Create `android/key.properties`** (already in `.gitignore`):
   ```properties
   storePassword=<your-password>
   keyPassword=<your-password>
   keyAlias=aura
   storeFile=/Users/<you>/.keystores/aura-release.jks
   ```
3. **Update `android/app/build.gradle.kts`:**
   ```kotlin
   import java.util.Properties
   import java.io.FileInputStream

   val keyPropsFile = rootProject.file("key.properties")
   val keyProps = Properties()
   if (keyPropsFile.exists()) keyProps.load(FileInputStream(keyPropsFile))

   android {
       signingConfigs {
           create("release") {
               keyAlias = keyProps["keyAlias"] as String? ?: ""
               keyPassword = keyProps["keyPassword"] as String? ?: ""
               storeFile = keyProps["storeFile"]?.let { file(it as String) }
               storePassword = keyProps["storePassword"] as String? ?: ""
           }
       }
       buildTypes {
           release {
               signingConfig = signingConfigs.getByName("release")
               proguardFiles(
                   getDefaultProguardFile("proguard-android-optimize.txt"),
                   "proguard-rules.pro"
               )
           }
       }
   }
   ```
4. **Verify:** `flutter build apk --release` completes. Run `apksigner verify --print-certs app-release.apk` and confirm the certificate fingerprint matches the generated keystore.
5. **Backup keystore** to a secure password manager (1Password, Bitwarden). Loss of the keystore means you can never update the app on Play Store.

### Definition of Done
- [ ] `flutter build apk --release` uses the production keystore
- [ ] `apksigner verify` shows correct certificate
- [ ] `key.properties` is confirmed gitignored
- [ ] Keystore backed up securely

---

## Task AQ-T2: Fix AuraBootReceiver Exported Flag
**Priority: MEDIUM | Effort: 15min | Owner: Android**

### Steps
1. Open `android/app/src/main/AndroidManifest.xml`
2. Change line:
   ```xml
   <!-- Before -->
   <receiver android:name=".AuraBootReceiver" android:exported="true">
   
   <!-- After -->
   <receiver android:name=".AuraBootReceiver" android:exported="false">
   ```
3. Verify device reboot still triggers the receiver by connecting to logcat and checking `AuraBootReceiver: onReceive` log line after a soft reboot (`adb shell reboot`).

### Definition of Done
- [ ] `android:exported="false"` committed
- [ ] Boot-completed receiver still fires on device reboot

---

## Task AQ-T3: Add Null Engine Guard in AuraCaptureActivity
**Priority: HIGH | Effort: 3h | Owner: Android/Kotlin**

### Steps
1. Open `AuraCaptureActivity.kt`
2. In `getCachedEngineId()` or the engine retrieval block, add null safety:
   ```kotlin
   val cachedEngine = FlutterEngineCache.getInstance().get(CAPTURE_ENGINE_ID)
   if (cachedEngine == null) {
       // Engine was evicted. Gracefully degrade to launching MainActivity
       // with a capture deep link instead of creating a conflicting cold engine.
       val fallbackIntent = Intent(this, MainActivity::class.java).apply {
           putExtra("launch_capture", true)
           addFlags(Intent.FLAG_ACTIVITY_CLEAR_TOP or Intent.FLAG_ACTIVITY_SINGLE_TOP)
       }
       startActivity(fallbackIntent)
       finish()
       return
   }
   ```
3. In `MainActivity.kt`, handle `launch_capture` extra in `onNewIntent` / `onResume` to push the capture route via the FlutterEngine.
4. Test by simulating engine eviction: reduce device RAM, send to background, return to foreground via the orb.

### Definition of Done
- [ ] `AuraCaptureActivity` does not crash on null engine
- [ ] Fallback path launches MainActivity → capture overlay
- [ ] No duplicate database connections observed in logcat

---

## Task AQ-T4: Create Typed PlatformChannelError
**Priority: MEDIUM | Effort: 4h | Owner: Flutter/Dart**

### Steps
1. Create `lib/platform/platform_error.dart`:
   ```dart
   sealed class PlatformChannelError {
     const PlatformChannelError();
   }
   
   final class PermissionDeniedError extends PlatformChannelError {
     final String permission;
     const PermissionDeniedError(this.permission);
   }
   
   final class ServiceNotRunningError extends PlatformChannelError {
     const ServiceNotRunningError();
   }
   
   final class SpeechRecognitionError extends PlatformChannelError {
     final String code;
     const SpeechRecognitionError(this.code);
   }
   
   final class UnknownPlatformError extends PlatformChannelError {
     final String message;
     const UnknownPlatformError(this.message);
   }
   ```
2. Update `overlay_channel.dart` and `speech_channel.dart` to map `PlatformException` codes to these types.
3. Update the capture feature layer to switch on `PlatformChannelError` subtype instead of string-matching error codes.

### Definition of Done
- [ ] `PlatformChannelError` sealed class implemented
- [ ] `overlay_channel.dart` and `speech_channel.dart` updated
- [ ] No raw `PlatformException` caught in feature layer

---

## Task AQ-T5: Add Database Schema Downgrade Guard
**Priority: LOW | Effort: 3h | Owner: Flutter/Dart**

### Steps
1. In `app_database.dart`, add a version check in `beforeOpen`:
   ```dart
   beforeOpen: (details) async {
     if (details.wasCreated) {
       await db.customStatement('PRAGMA foreign_keys = ON');
       await db.customStatement('PRAGMA journal_mode = WAL');
     }
     // Guard against future downgrade
     final currentVersion = details.versionNow;
     final codeVersion = schemaVersion;
     if (currentVersion > codeVersion) {
       throw StateError(
         'Database schema version $currentVersion is newer than app '
         'schema version $codeVersion. Please update the app.'
       );
     }
   }
   ```
2. Catch this `StateError` in the Riverpod `databaseProvider` and show an `AlertDialog` with: *"Your AURA data was created with a newer version of AURA. Please update the app to access your data."*

### Definition of Done
- [ ] Version guard implemented in `beforeOpen`
- [ ] Error caught by `databaseProvider` with user-friendly dialog

---

## Task AQ-T6: Verify ProGuard Release Build
**Priority: MEDIUM | Effort: 4h | Owner: Android/QA**

### Steps
1. Run: `flutter build apk --release`
2. Install on a physical device (not emulator): `adb install build/app/outputs/flutter-apk/app-release.apk`
3. Execute smoke test checklist:
   - [ ] App launches without crash
   - [ ] Onboarding completes
   - [ ] Voice capture starts (mic permission granted)
   - [ ] Share-to-AURA receives a text share and shows the share screen
   - [ ] OCR (ML Kit) works on a shared image with text
   - [ ] Notification appears and tapping it navigates to the correct screen
   - [ ] Notification action button (MARK_DONE) works
4. If any step fails, inspect logcat for `ClassNotFoundException` or `MethodNotFoundException` and add the missing keep rule to `proguard-rules.pro`.

### Definition of Done
- [ ] All 6 smoke test steps pass on release APK
- [ ] No ProGuard-related crashes in logcat
