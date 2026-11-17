# Part 01 — Architecture & Code Quality Findings

<!-- Audit scope: build config, static analysis, layering, native/Dart boundaries -->

---

## Finding AQ-01 — Release Build Uses Debug Signing Key
**Severity: CRITICAL (Release Blocker)**

**Location:** `android/app/build.gradle.kts` line 34

```kotlin
release {
    signingConfig = signingConfigs.getByName("debug")  // WRONG
    ...
}
```

**Impact:** Any APK/AAB built with `flutter build apk --release` is signed with the insecure debug keystore. This APK cannot be uploaded to the Google Play Store. If distributed directly, users cannot upgrade it later without uninstalling (certificate mismatch). The debug keystore's private key is world-readable on developer machines and version-controlled.

**Required Fix:**
1. Generate a production keystore: `keytool -genkey -v -keystore aura-release.jks ...`
2. Store credentials in `android/key.properties` (gitignored)
3. Load from `key.properties` in `build.gradle.kts` via `signingConfigs { release { ... } }`

---

## Finding AQ-02 — Flutter Analyze Status: Pending (Outdated Flutter Version)
**Severity: MEDIUM**

The local Flutter installation is outdated (there is a newer version available). `flutter analyze` was still running at audit time but prior audit sessions confirmed the project compiles cleanly. The outdated SDK means the analyzer may miss deprecation warnings introduced in newer SDK versions.

**Impact:** Potential undetected lint warnings; analysis results not fully trusted against current best practices.

**Required Fix:** Run `flutter upgrade` on the CI machine and developer workstations. Pin the Flutter version in `.fvmrc` or a Flutter Version Manager config to ensure consistency across team.

---

## Finding AQ-03 — Dual FlutterEngine Context Lifecycle Risk
**Severity: HIGH**

`MainActivity.kt` prewarms two additional FlutterEngine instances (`capture_engine_id`, `share_engine_id`) on app launch. These engines run the full Dart entrypoint (`main.dart`) with a special `/capture-overlay` initial route to suppress redundant operations.

**Risks identified:**
- If `MainActivity` is destroyed by the OS (low memory), the prewarmed engines are evicted from `FlutterEngineCache`. When `AuraCaptureActivity` then tries to retrieve `capture_engine_id`, it gets `null` and falls back to creating a *new cold engine* — this cold engine's `/capture-overlay` route will attempt to initialize all providers, including database and notification subscriptions, which may conflict with or duplicate the surviving main engine.
- `AuraChannelRegistrar.registerWith(activity)` is called per-activity, which re-registers MethodChannel handlers. If the activity finishes while a platform call is in-flight, the channel handler is torn down mid-call.

**Required Fix:**
- Add a null-safety guard in `AuraCaptureActivity` that gracefully degrades (e.g., launches `MainActivity` with a capture deeplink) rather than silently creating a conflicting cold engine.
- Audit `AuraChannelRegistrar` for proper channel cleanup on `FlutterEngine.destroy()`.

---

## Finding AQ-04 — AuraBootReceiver Exported Flag Mismatch
**Severity: MEDIUM**

The `AndroidManifest.xml` declares `AuraBootReceiver` with `android:exported="true"`, but the architecture doc (`09-startup-sequence.md`) shows it should be `android:exported="false"`.

```xml
<!-- Current (Manifest) -->
<receiver android:name=".AuraBootReceiver" android:exported="true">

<!-- Required (per Architecture doc) -->
<receiver android:name=".AuraBootReceiver" android:exported="false">
```

**Impact:** With `exported=true`, any app on the device can send an arbitrary `BOOT_COMPLETED` broadcast to `AuraBootReceiver`, triggering the overlay service restart and alarm resynchronization on demand. This is an unnecessary attack surface.

**Required Fix:** Set `android:exported="false"`. The system `BOOT_COMPLETED` broadcast is still delivered regardless of the exported flag.

---

## Finding AQ-05 — Platform Channel Errors Surface as Untyped PlatformExceptions
**Severity: MEDIUM**

Platform channel method calls in `overlay_channel.dart` and `speech_channel.dart` catch `PlatformException` but the error codes are not mapped to typed domain errors before reaching the Dart UI layer. A `PlatformException(code: "PERM_DENIED", message: "Overlay permission denied")` has to be string-matched in the UI layer.

**Impact:** Fragile error handling; adding a new error code in Kotlin requires changes in multiple Dart callsites. Hard to test.

**Required Fix:** Create a `PlatformChannelError` sealed class or enum in the platform layer and map all `PlatformException` codes to typed errors before returning to the feature layer.

---

## Finding AQ-06 — Hardcoded "Offline" Toast Messages in English Only
**Severity: LOW**

AI fallback notices (`"AI rate limit reached — parsed offline."`, `"No API key set — using offline parser."`) are hardcoded English strings directly in `LlmApiDataSource`. The app has no localization layer.

**Impact:** Low now (single-language app), but creates technical debt for future i18n and makes string testing brittle.

**Required Fix:** Extract all user-visible strings to a constants file or prepare the l10n scaffold as a future phase.

---

## Finding AQ-07 — Database Migration Gap Risk (v4 is Latest)
**Severity: LOW**

`app_database.dart` implements schema migrations v1 → v2 → v3 → v4. There are no automated downgrade tests, and no version check to prevent a user from installing a *older* APK on top of a newer schema (which would panic Drift).

**Impact:** If a beta user installs a newer APK and then receives an older APK (e.g., via direct distribution), the app will crash on the older APK because the schema version in the SQLite file exceeds what the code expects.

**Required Fix:** Document the minimum supported APK version that can upgrade from each schema version. Add a `SchemaVersion.too_new` guard that shows an actionable error instead of crashing.

---

## Finding AQ-08 — proguard-rules.pro Not Audited
**Severity: MEDIUM**

The build config references `proguard-rules.pro` for R8 minification but the tech stack doc mentions it has "keep rules for Latin ML Kit, Kotlin Coroutines, and SQLite embedding." This file was not verified to exist with complete rules.

**Impact:** Incorrect or incomplete ProGuard rules cause runtime `ClassNotFoundException` or silent method stripping in release builds, which only manifests after minification — not during debug testing.

**Required Fix:** Run `flutter build apk --release` in a clean environment and execute a smoke test of all features. Verify ML Kit OCR, notification callbacks, and Drift migrations all function in the release build.
