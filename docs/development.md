# Development

Everything here was checked on 24 December 2026 against commit `5cae9f7`, in clean copies of the repository on Windows 11.

## What you need

| Tool | Version | Note |
|---|---|---|
| Flutter | 3.32.4 (Dart 3.8.1) | `.fvmrc` says 3.22.3, which is wrong: `pubspec.lock` needs 3.32 or later |
| JDK | 17 or 21 | The checks here used 21 |
| Android SDK | Platform 35, NDK 27.0.12077973 | Platform 36 will be needed for Google Play |

## First run

```bash
flutter pub get
```

```bash
dart run build_runner build --delete-conflicting-outputs
```

The second step is required. Two generated files, `daily_log_dao.g.dart` and `shared_content_dao.g.dart`, are ignored by git while the other five are committed. Without it a fresh clone does not compile (K-09).

```bash
flutter run
```

You do not need a `.env` file. The app looks for one but can never load it (K-86).

### AI key

Enter it in the app under Settings, or pass it for a development build:

```bash
flutter run --dart-define=LLM_API_KEY=your-key --dart-define=LLM_BASE_URL=https://generativelanguage.googleapis.com/v1beta/openai --dart-define=LLM_MODEL=your-model
```

Leave out the final slash of the base URL. With it, every request returns 404 (K-04). Pick a model your provider currently lists, because the built-in names are retired (K-05). Values saved in Settings win over these.

Never build a release with a key inside it. Anyone can extract it from the app.

## Checks

| Check | Command | Result at `5cae9f7` |
|---|---|---|
| Static analysis | `flutter analyze` | Clean after code generation. 26 errors on a fresh clone |
| Tests | `flutter test` | 85 of 85 pass after code generation. 11 of 19 files fail to load on a fresh clone |
| Coverage | `flutter test --coverage` | 18.4% of the lines in the files tests load. Files that no test loads are not counted |
| Release build | `flutter build appbundle --release` | **Fails** (K-01) |

After the bad characters in `network_security_config.xml` were fixed in a scratch copy, the release build succeeded. The bundle is 66 MB, of which about 19 MB is debug symbols and 13 to 14 MB is code for each 64-bit device type. All native libraries passed the 16 KB page-size check.

### What the tests cover

| Area | Line coverage |
|---|---|
| Onboarding | 88% |
| Theme | 83% |
| Reminders | 52% |
| Database access | 28% |
| Capture | 21% |
| Notes | 7% |
| Alarms | 2% |
| Home, workspaces | 1% |
| Tasks, settings | 0% |

Nothing tests Kotlin, the platform channels, the capture state machine, sharing, migrations, or whether Android can deliver a notification. **All tests pass while the app's main features are broken**, so a green run is not evidence that a build works.

## Continuous integration

[.github/workflows/ci.yml](../.github/workflows/ci.yml) runs analysis and tests, but only for `main` and `master`. Work happens on `Ver3`, so it has never run. It would fail if it did, because it has no code generation step. It also uses the newest stable Flutter instead of a fixed version, and never builds the Android app.

## Release build

1. Create an upload key once and store it outside the repository. The command is in [key.properties.example](../android/key.properties.example).
2. Copy that file to `android/key.properties` and fill it in. Git ignores it.
3. Raise the version in `pubspec.yaml`. The number after `+` must grow with every upload.
4. Build:

```bash
flutter build appbundle --release
```

If `key.properties` is missing, the build **quietly uses the debug key** and still reports success (K-07). Check the signer before uploading:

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
- **File encoding.** Commit `22d3fd0` re-saved several files with the wrong encoding and dropped `$variables` from strings. It caused K-01 and K-11. Use UTF-8 without a byte-order mark, and be careful with PowerShell 5.1 commands that rewrite files.
- **Time zones in tests.** `tz.local` throws until time zones are initialised.
- **Branches.** `Ver3` is the working branch and GitHub's default. `main` is 51 commits behind it. `Ver2` holds the version before the August rebuild, including the original design documents.
