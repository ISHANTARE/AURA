# Android native layer

Eight Kotlin files in `android/app/src/main/kotlin/com/aura/aura/`, and their Dart counterparts in [lib/platform/](../lib/platform/).

| File | Role |
|---|---|
| `MainActivity.kt` | Launcher activity. Hosts the main engine, pre-warms the capture engine, receives ringtone picker results |
| `AuraCaptureActivity.kt` | Transparent voice capture sheet, using the cached capture engine |
| `AuraShareActivity.kt` | Share target. Copies files to the cache and starts its own engine |
| `AuraOverlayService.kt` | Foreground service that draws and moves the floating orb |
| `AuraTileService.kt` | Quick Settings tile |
| `AuraBootReceiver.kt` | Restarts the orb after a reboot. Does nothing for reminders |
| `AuraChannelRegistrar.kt` | Registers the overlay, share, Do Not Disturb and speech channels |
| `AuraSpeechChannel.kt` | Wraps Android's `SpeechRecognizer` |

## Build settings

| Setting | Value |
|---|---|
| Application ID | `com.aura.aura`. Cannot change after the first Play upload |
| Minimum SDK | 26 (Android 8.0) |
| Compile and target SDK | 36 (Android 16), set in `app/build.gradle.kts` because Flutter 3.32.4 defaults to 35 |
| Version | 2.1.1, code 3, from `pubspec.yaml` |
| Android Gradle Plugin, Gradle, Kotlin | 8.9.1, 8.12, 2.1.0 |
| NDK | 27.0.12077973 |
| Code shrinking | On for release. Flutter's Gradle plugin enables it, so it is not visible in the app's Gradle file |
| Signing | `android/key.properties`. Without it a release build stops, unless `AURA_ALLOW_DEBUG_SIGNING=true` is set, as in CI |

## Permissions

| Permission | Why |
|---|---|
| `RECORD_AUDIO` | Voice capture |
| `SYSTEM_ALERT_WINDOW` | Floating orb. The user grants it in system settings |
| `FOREGROUND_SERVICE`, `FOREGROUND_SERVICE_SPECIAL_USE` | Keeps the orb alive |
| `POST_NOTIFICATIONS` | Reminders |
| `SCHEDULE_EXACT_ALARM` | Reminders at the exact minute |
| `RECEIVE_BOOT_COMPLETED` | Restarts the orb and schedules reminders again after a reboot |
| `INTERNET` | AI provider, link previews |
| `ACCESS_NOTIFICATION_POLICY` | **Not used.** Remove it (K-133) |

Plugins add `ACCESS_NETWORK_STATE` and `VIBRATE`.

Missing: `USE_FULL_SCREEN_INTENT`, if alarms are to open over the lock screen (K-10).

## Components

| Component | Open to other apps | Notes |
|---|---|---|
| `MainActivity` | Yes, launcher | `singleTask` |
| `AuraCaptureActivity` | No | `singleTask`, `noHistory`, empty task affinity, hidden from recents |
| `AuraShareActivity` | Yes, share target | Same flags. Accepts text, image, audio, video, PDF |
| `AuraOverlayService` | No | Type `specialUse`, subtype `assistantOverlay` |
| `AuraTileService` | Only to the system | |
| `AuraBootReceiver` | No | |
| `ScheduledNotificationReceiver`, `ScheduledNotificationBootReceiver`, `ActionBroadcastReceiver` | No | From `flutter_local_notifications`, which does not declare them itself. Without them no scheduled notification or button works. A test checks that they are there |

The empty task affinity and `excludeFromRecents` stop capture and share from appearing as extra app cards.

## The floating orb

A foreground service that owns an 80 dp overlay window with a 56 dp circle drawn on a canvas.

| Gesture | Result |
|---|---|
| Tap | Opens voice capture |
| Hold for 600 ms | Opens the main app |
| Drag | Moves the orb. It snaps to the nearest side and the position is saved |

It starts from Settings, on every app launch if the permission is granted, whenever the accent colour loads or changes, and after a reboot if it was on. Hiding it in Settings therefore lasts only until the next launch (K-41).

## Channel contract

Channel names are in [channels.dart](../lib/platform/channels.dart), except `aura/capture_activity`, which is written out in two Dart files. No Kotlin handler ever returns an error. Failures come back as `false`, `null` or, in some cases, success.

### `aura/overlay` (methods)

| Method | Arguments | Returns | Notes |
|---|---|---|---|
| `startOverlay` | `colorHex?` | bool | False without permission |
| `stopOverlay` | | true | |
| `updateOrbColor` | `colorHex` | true | Starts the orb if it is not running |
| `isOverlayRunning` | | bool | |
| `isOverlayPermissionGranted` | | bool | |
| `requestOverlayPermission` | | null | Opens system settings. The outcome is not reported |
| `openAppRoute` | `route` | true | No effect if the main app is already running (K-120) |
| `pickSound` | `type`, `currentUri`, `title` | map or null | `title` is ignored |
| `clearNativePrefs` | | true | Used by Reset App Data |

Unused: `updateOverlayColor`, `checkOverlayPermission`, `ping`, `pickAlarmSound`, `pickNotificationSound`, and the Dart listener for `onOrbTapped`, which Kotlin never sends.

### `aura/speech`

| Direction | Name | Status |
|---|---|---|
| Dart to Kotlin | `startListening(localeId?)` | Always returns true, even without microphone permission |
| Dart to Kotlin | `stopListening`, `cancelListening` | Work |
| Dart to Kotlin | `isAvailable` | Works, never called |
| Dart to Kotlin | `getAvailableLocales` | Not implemented in Kotlin |
| Events to Dart | `aura/speech/partial` | Works. Final text is also sent here |
| Events to Dart | `aura/speech/audioLevel` | Works, 0 to 1 |
| Events to Dart | `aura/speech/speechState`, `aura/speech/speechError` | Sent, but Dart never listens |
| Kotlin to Dart | `onSpeechStateChanged`, `onSpeechError`, `onTranscriptReady` | Dart waits for these, Kotlin never sends them |

The last two rows are K-24: the two sides were rewritten at different times and no longer match.

### `aura/share`

| Name | Direction | Notes |
|---|---|---|
| `getInitialSharePayload` | Dart to Kotlin | JSON text or null. The saved copy is never cleared |
| `close` | Dart to Kotlin | Closes the share activity |
| `onShareReceived` | Kotlin to Dart | A new share while the screen is open |

### `aura/capture_activity`

| Name | Direction |
|---|---|
| `close` | Dart to Kotlin |
| `restartCapture` | Kotlin to Dart, each time the capture activity becomes visible |

### Do Not Disturb

| Name | Kind | Notes |
|---|---|---|
| `com.aura.aura/dnd` `isDndActive` | Method | Works |
| `com.aura.aura/dnd` `getDndFilter` | Method | Not implemented in Kotlin, never called |
| `com.aura.aura/dnd_events` | Events | A bool on each change |

## Choices that look odd but are deliberate

- **Register new channels in `AuraChannelRegistrar`**, so that every engine gets them.
- **`startActivityForResult` for the ringtone picker**: `FlutterActivity` does not support the newer API directly.
- **Permissions are requested after the first frame**: asking earlier crashed on Android 16.
- **R8 `-dontwarn` rules for ML Kit** cover language packs that are not bundled.

## Network security

[network_security_config.xml](../android/app/src/main/res/xml/network_security_config.xml) allows plain HTTP only for `localhost`, `127.0.0.1` and `10.0.2.2`. It applies to Android's own networking. **Dart's HTTP client ignores it**, so it does not protect AI requests (K-131).

## Tests

[android_project_test.dart](../test/android/android_project_test.dart) checks the receivers in the manifest and that the XML files are valid. Nothing covers the Kotlin code or `lib/platform`.
