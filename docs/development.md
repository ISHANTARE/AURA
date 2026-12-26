# Development

Checked on 25 December 2026 on Windows 11.

## What you need

| Tool | Version | Note |
|---|---|---|
| Flutter | 3.32.4 (Dart 3.8.1) | Set in `.fvmrc` and in the CI file. Change both together |
| JDK | 17 or 21 | The checks here used 21 |
| Android SDK | Platform 36, NDK 27.0.12077973 | Gradle downloads what is missing |

## First run

```bash
flutter pub get
```

```bash
flutter run
```

There is no `.env` file and no key in the build. To try the AI, enter a key in the app under Settings, AI.

The generated `*.g.dart` files are committed. After changing a table or a DAO, generate them again and commit the result. A change of a table also needs a migration, see [database.md](database.md).

```bash
dart run build_runner build --delete-conflicting-outputs
```

## Checks

| Check | Command | Takes about |
|---|---|---|
| Format | `dart format lib test` | 2 seconds |
| Analysis | `flutter analyze` | 10 seconds |
| Dart tests | `flutter test` | 1 minute |
| Kotlin tests | `./gradlew :app:testDebugUnitTest`, in `android/` after one build of the app | 20 seconds, the first time a few minutes |
| Release | `flutter build appbundle --release` | 3 minutes. Needs a signing key, see [below](#release-build) |

### What the tests cover

| Folder | Checks |
|---|---|
| `test/app` | The whole app with a pretended phone: taps, sheets, sharing, permissions, settings. Every screen on small and large phones, with double text size |
| `test/features` | The rules: reading sentences and AI answers, saving, undo, repeating, planning alerts, export and import |
| `test/database` | Every migration since version 2, and two connections at once |
| `test/core` | Colours, AI settings, shared widgets |
| `test/android` | Manifest, resources, and the names that both languages share |
| `android/app/src/test` | When a repeating alert comes again |

[run_app.dart](../test/helpers/run_app.dart) starts the app in a test, and [fake_phone.dart](../test/helpers/fake_phone.dart) plays the phone.

**No test proves that an alarm rings.** Android decides that, so it needs a phone.

Screen tests use the real clock. A sentence such as "tomorrow at 10" is asked about after midnight, so write "every day at 10 am" in them.

## Continuous integration

[ci.yml](../.github/workflows/ci.yml) runs on every push to `main` and `Ver3` and on every pull request. One job checks the generated code, analyses and runs the Dart tests. The other builds the release and runs the Kotlin tests.

CI has no signing key, so it sets `AURA_ALLOW_DEBUG_SIGNING=true`. **Never publish a bundle built that way.**

## Release build

1. Create an upload key once and store it outside the repository. The command is in [key.properties.example](../android/key.properties.example).
2. Copy that file to `android/key.properties` and fill it in. Git ignores it.
3. Raise the version in `pubspec.yaml`. The number after `+` must grow with every upload.
4. Build:

```bash
flutter build appbundle --release
```

Without `key.properties` the build stops and says so. Check the signer before uploading. It must not say `Android Debug`:

```bash
jarsigner -verify -verbose -certs build/app/outputs/bundle/release/app-release.aab
```

The rest is in [play-store-release.md](play-store-release.md).

## Testing on a phone

Do this with a **release** build before every upload, on at least one phone with Android 14 or later and one from a brand that saves battery strictly, such as Xiaomi, Oppo or Vivo.

| # | Do | Expect |
|---|---|---|
| 1 | Install fresh, go through the first start and refuse everything | The app works. Home says what is missing |
| 2 | Open the app several times | The microphone sign of Android stays off |
| 3 | Set a reminder for two minutes ahead and close the app | It arrives. A tap opens the item, "Done" and "Snooze" work |
| 4 | Set an alarm and lock the phone | It rings on the lock screen until Stop or Snooze |
| 5 | Set an alarm, restart the phone and do not unlock it | It rings |
| 6 | Let an alarm ring for ten minutes | It ends and says that it was missed |
| 7 | Speak from the app, the floating button, the tile and the long press on the icon | The item is saved, with Undo |
| 8 | Speak without a connection, with an AI key set | The words wait on Home and are read later |
| 9 | Share a text, a link, a picture and two things in a row | Each opens its own page |
| 10 | Export, delete everything, import | Everything is back, and reminders arrive again |
| 11 | Change the time zone | 7 o'clock stays 7 o'clock |
| 12 | Update the app from the version in the store | Data, alarms and the floating button are still there |

What was tried so far is in [known-issues.md](known-issues.md#not-tried-on-a-phone-yet).

## Traps

- **Three engines, one app.** Read [architecture.md](architecture.md) before touching startup, settings or the database.
- **File encoding.** UTF-8 without a byte-order mark. PowerShell 5.1 commands that rewrite files change it. Commit `22d3fd0` broke the release build that way.
- **Release only.** The release build removes and renames code. Something can work in a debug build and fail in the store, so test the release.
- **Branches.** `Ver3` is GitHub's default branch. `main` is far behind it.
