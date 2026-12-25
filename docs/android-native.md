# Android native layer

Kotlin code in [android/app/src/main/kotlin/com/aura/aura](../android/app/src/main/kotlin/com/aura/aura/).

| File | Role |
|---|---|
| `AuraActivity` | What the three screens written in Dart share: channels, results from other apps |
| `MainActivity` | The app. Notifications open it with a route |
| `SoundChannel`, `FilesChannel` | Choosing a sound, and saving, opening and showing files |
| **`alerts/`** | |
| `AlertsChannel` | The Dart side's door to everything below |
| `AlertScheduler` | Holds the plan with Android's alarm clock, delivers it, repeats weekly alerts |
| `AlertStore`, `Alert` | The plan and the pressed buttons, in storage that opens before the first unlock |
| `AlertReceiver`, `SystemEventReceiver` | Android's calls: something is due, a button, a restart, a new clock |
| `AlertNotifier` | Channels and every notification |
| `AlarmRingService`, `AlarmActivity` | Sound and vibration, and the screen with Stop and Snooze |
| `BackgroundWork` | Runs `backgroundMain` in Dart without a screen |
| **`capture/`** | |
| `CaptureActivity` | The capture sheet over other apps |
| `OrbService`, `OrbView`, `OrbChannel` | The floating button |
| `CaptureTileService` | The Quick Settings tile |
| `SpeechChannel` | The phone's speech service |
| **`share/`** | |
| `ShareActivity`, `SharedContent` | What another app shared. Files are copied first. Each share opens a page of its own, or Android would only show an earlier one again. A page left open stays in the list of recent apps, a finished one leaves it |

How alerts work is in [reminders-and-notifications.md](reminders-and-notifications.md).

## Build settings

| Setting | Value |
|---|---|
| Application ID | `com.aura.aura`. It can never change after the first upload |
| Android versions | From 8.0 (API 26). Built for and targets 16 (API 36) |
| Gradle, Android plugin, Kotlin | 8.12, 8.9.1, 2.1.0 |
| Code shrinking | On for release, by Flutter's Gradle plugin |
| Processors | `arm64-v8a`, `armeabi-v7a`, `x86_64`. The 32-bit `x86` library of ML Kit is left out, because Flutter cannot run there |
| Signing | `android/key.properties`. Without it a release build stops, see [development.md](development.md#release-build) |

## Permissions

| Permission | Why |
|---|---|
| `RECORD_AUDIO` | Speaking |
| `INTERNET`, `ACCESS_NETWORK_STATE` | AI provider, title of a shared link. The second one comes from `connectivity_plus` |
| `POST_NOTIFICATIONS` | Reminders and alarms |
| `SCHEDULE_EXACT_ALARM` | The right minute |
| `USE_FULL_SCREEN_INTENT` | An alarm over the locked screen |
| `FOREGROUND_SERVICE_SYSTEM_EXEMPTED` | Ringing. Android allows this type to apps with exact alarms |
| `WAKE_LOCK`, `VIBRATE` | Ringing |
| `RECEIVE_BOOT_COMPLETED` | Alerts and the floating button after a restart |
| `SYSTEM_ALERT_WINDOW`, `FOREGROUND_SERVICE_SPECIAL_USE` | The floating button |
| `FOREGROUND_SERVICE` | Both services |

`USE_EXACT_ALARM` is left out on purpose. Google Play allows it only to apps whose main purpose is an alarm, a timer or a calendar.

## What other apps can reach

Only three components are exported: `MainActivity`, `ShareActivity`, and the tile, which only the system may call. A test checks this list.

Other apps can start the first two with any content. So `AuraActivity` ignores what an intent says about routes, engines and Dart arguments, `openRoute` accepts only known screens, and shared text and files are limited in size and number.

## Channels

| Channel | Dart side | Methods |
|---|---|---|
| `aura/alerts` | `alerts_channel.dart` | To Kotlin: `replaceAll`, `pendingActions`, `confirmActions`, `followTimeZone`, `confirmTimeZone`, `clear`, `status`, `openSettings`, `backgroundDone`. To Dart: `sync` |
| `aura/navigation` | `app.dart` | To Kotlin: `takeRoute`. To Dart: `routeWaiting` |
| `aura/capture` | `sheet_app.dart` | To Kotlin: `close`. To Dart: `opened` |
| `aura/speech`, `aura/speech/events` | `speech_channel.dart` | `start`, `stop`, `cancel`. Events: `partial`, `result`, `level`, `error` |
| `aura/orb` | `orb_channel.dart` | `isOn`, `isAllowed`, `openPermission`, `turnOn`, `turnOff`, `setColor` |
| `aura/sounds` | `sound_channel.dart` | `pick`, `title` |
| `aura/files` | `files_channel.dart` | `saveText`, `openText`, `view` |
| `aura/share` | `share_channel.dart` | `content`, `close` |

If something goes wrong, Kotlin answers with an error. It never pretends that it worked.

## The floating button

A foreground service that shows one small window over other apps. Off until the user switches it on in Settings.

- A tap opens the capture sheet, a long press opens AURA, and it can be dragged to either side.
- It hides while a screen of AURA is open.
- Its notification has a "Turn off" button.
- After a restart, an update, or if Android ended it, it comes back only if it was on.

## Choices that look odd but are deliberate

- **The alert plan is written to device-protected storage.** An alarm must ring after the phone restarted at night, before anyone unlocks it.
- **One thread does all alert work,** `AlertScheduler.worker`, so that changes happen in order.
- **Pending intents carry their identity in the data address.** Android ignores extras when it compares them, and would mix up two alarms.
- **A ringing alarm is written down in `AlertStore.ringing` until it is stopped.** `AlarmRingService.check` goes on with it if AURA was ended, updated or the phone restarted meanwhile. It runs once a minute while an alarm rings, after a restart or an update, and when AURA is opened. Android's own way, `START_REDELIVER_INTENT`, waits twice as long as the alarm had rung, and forgets it in a restart.
- **`enableOnBackInvokedCallback` is false.** With Flutter 3.32, the back gesture of Android 16 would skip the questions about unsaved text.
- **`startActivityForResult`** is used because Flutter's activity does not offer the newer way.

## Tests

[android_project_test.dart](../test/android/android_project_test.dart) checks the manifest, the resources and the names shared by both languages. [AlertTest.kt](../android/app/src/test/kotlin/com/aura/aura/alerts/AlertTest.kt) checks the arithmetic of repeating alerts. Everything that depends on Android is checked on a phone.
