# Development

Everything here was checked on 24 December 2026 on the branch `fix/release-blockers`, on Windows 11.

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

The generated `*.g.dart` files are committed. After changing a table or a DAO, generate them again and commit the result. CI fails if they are out of date:

```bash
dart run build_runner build --delete-conflicting-outputs
```

You do not need a `.env` file. The app looks for one but can never load it (K-86).

### AI key

Enter it in the app under Settings, or pass it for a development build:

```bash
flutter run --dart-define=LLM_API_KEY=your-key --dart-define=LLM_BASE_URL=https://generativelanguage.googleapis.com/v1beta/openai --dart-define=LLM_MODEL=your-model
```

Without the last two, the app uses Gemini and its default model from [ai_providers.dart](../lib/core/config/ai_providers.dart). Values saved in Settings win over these.

Never build a release with a key inside it. Anyone can extract it from the app.

## Checks

| Check | Command | Result |
|---|---|---|
| Static analysis | `flutter analyze` | Clean |
| Tests | `flutter test` | 125 of 125 pass, in about 30 seconds |
| Coverage | `flutter test --coverage` | 25% of the lines in the files tests load. Files that no test loads are not counted |
| Release build | `flutter build appbundle --release` | Builds. Needs a signing key, see [below](#release-build) |

The bundle is 66 MB, of which about 19 MB is debug symbols and 13 to 14 MB is code for each 64-bit device type. All native libraries passed the 16 KB page-size check during the review.

### What the tests cover

| Area | Line coverage |
|---|---|
| Onboarding | 88% |
| Settings | 72% |
| Core (theme, routing, shared services) | 58% |
| Reminders | 56% |
| Capture | 37% |
| Database access, without generated code | 22% |
| Notes | 7% |
| Alarms, workspaces, home | 1 to 2% |
| Tasks | 0% |

Nothing tests Kotlin, sharing, migrations, or whether Android really delivers a notification. In December 2026 all 85 tests of the time passed while the app's main features were broken, so **a green run is not evidence that a build works on a phone**.

Widget tests that show the app's fonts should call `holdBackDownloadedFonts()` from [fonts.dart](../test/helpers/fonts.dart), so that they do not depend on the network.

## Continuous integration

[.github/workflows/ci.yml](../.github/workflows/ci.yml) runs on every push to `main` and `Ver3` and on every pull request. One job checks the generated code, analyses and tests. The other builds the Android release.

CI has no signing key, so it sets `AURA_ALLOW_DEBUG_SIGNING=true`. **Never publish a bundle built that way.** The workflow has not run on GitHub yet, because these changes have not been pushed.

## Release build

1. Create an upload key once and store it outside the repository. The command is in [key.properties.example](../android/key.properties.example).
2. Copy that file to `android/key.properties` and fill it in. Git ignores it.
3. Raise the version in `pubspec.yaml`. The number after `+` must grow with every upload.
4. Build:

```bash
flutter build appbundle --release
```

If `key.properties` is missing, the build stops and says so. Check the signer before uploading. It must not say `Android Debug`:

```bash
jarsigner -verify -verbose -certs build/app/outputs/bundle/release/app-release.aab
```

The rest of the release process is in [play-store-release.md](play-store-release.md).

## Testing on a device

These need a real phone. The list comes from an earlier plan that was never carried out, and running it once would have found the worst defects:

1. Open the app from cold with microphone permission granted. The microphone indicator must stay off.
2. Set a reminder for two minutes ahead, close the app, and wait.
3. Set a weekday alarm, restart the phone, and check that it rings.
4. Tap a reminder with the app closed. It should open the item.
5. Tap MARK DONE and SNOOZE on a notification.
6. Capture by orb, Quick Settings tile and in-app button.
7. Capture offline, go online, and check the result.
8. Share a text, an image, and two items in a row.
9. Go through onboarding on a fresh install, using only the buttons.
10. Reset app data, and check that everything is gone.

Use at least one phone on Android 14 or later, and one from a brand with strict battery management, such as Xiaomi, Oppo or Vivo.

## Traps

- **Three engines, one app.** Read [architecture.md](architecture.md#the-three-engines) before touching startup, preferences or the database.
- **File encoding.** Commit `22d3fd0` re-saved several files with the wrong encoding and dropped `$variables` from strings. It broke the release build and the notification buttons. Use UTF-8 without a byte-order mark, and be careful with PowerShell 5.1 commands that rewrite files.
- **Notification buttons run in their own isolate.** Nothing from the app is initialised there, neither time zones nor plugins.
- **Time zones in tests.** `tz.local` throws until time zones are initialised.
- **Branches.** `Ver3` is the working branch and GitHub's default. `main` is 51 commits behind it. `Ver2` holds the version before the August rebuild, including the original design documents.
