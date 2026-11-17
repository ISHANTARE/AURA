# Part 06 — Operational Readiness Findings

<!-- Audit scope: release signing, distribution, versioning, CI/CD, monitoring -->

---

## Finding OPS-01 — Release Build Uses Debug Signing Key
**Severity: CRITICAL (Release Blocker)**

*(Also documented in Part 01 — AQ-01 and Part 02 — SEC-01)*

`android/app/build.gradle.kts` line 34 uses the debug keystore for release builds. This is the single most critical blocker for any APK distribution — whether to internal testers, beta testers via Firebase App Distribution, or the Google Play Store.

**Status:** Must be fixed before the first APK is sent to any external party.

See [Part 02 — SEC-01](./02-findings-security.md) for the full fix implementation.

---

## Finding OPS-02 — No Privacy Policy or Data Disclosure
**Severity: HIGH (Beta Blocker)**

AURA collects and processes:
- Voice audio (transcribed locally via Android SpeechRecognizer — no audio leaves the device)
- User-typed text and task content (stored locally in SQLite only)
- AI provider API keys (stored in Android Keystore — not transmitted to developer servers)
- Content shared via the Android share target (images, text, PDFs — processed on-device)

However, there is **no Privacy Policy document**. This is required for:
- **Google Play Store listing** (mandatory for any app that handles personal data)
- **Firebase App Distribution** (requires a privacy disclosure if using crash reporting)
- **Beta tester agreements** (testers need to know what data is stored where)

**Required Fix:**
1. Draft a Privacy Policy clearly stating:
   - All data is stored locally on the device
   - Audio is never transmitted to developer servers
   - API keys are transmitted only to the user's chosen AI provider (Gemini, OpenRouter, etc.)
   - The developer has no access to user data
2. Host the policy at a public URL (e.g., GitHub Pages or Notion)
3. Link it in the onboarding wizard (first screen)
4. Link it in Settings > About

---

## Finding OPS-03 — No Beta Distribution Pipeline
**Severity: HIGH**

There is no configured distribution channel for beta testers. Without this, distributing APKs means:
- Manual APK file sharing (via email, Google Drive, Telegram)
- No version tracking (testers may run outdated versions)
- No crash report aggregation linked to versions
- No feedback channel

**Required Fix (Choose one):**

**Option A — Firebase App Distribution (Recommended for beta):**
```bash
npm install -g firebase-tools
firebase login
firebase appdistribution:distribute app-release.apk \
  --app YOUR_FIREBASE_APP_ID \
  --groups "beta-testers" \
  --release-notes "Beta v2.1.1 — Initial external testing"
```

**Option B — Google Play Internal Testing:**
- Create a Google Play developer account ($25 one-time)
- Upload AAB to Internal Testing track
- Share the opt-in link with testers (max 100 testers, no review required)

**Option C — GitHub Releases:**
- Add a GitHub Actions workflow that builds and attaches the APK to each GitHub Release tag
- Testers download from the Releases page
- Simple but no crash reporting

---

## Finding OPS-04 — No Changelog or Release Notes Process
**Severity: MEDIUM**

`pubspec.yaml` shows `version: 2.1.1+3` but there is no `CHANGELOG.md`, no Git tagging convention, and no release notes template. Beta testers and future production users will have no way to know what changed between versions.

**Required Fix:**
1. Create `CHANGELOG.md` using [Keep a Changelog](https://keepachangelog.com/) format.
2. Add a Git tagging convention: `git tag v2.1.1 -m "Beta release — core voice capture"`.
3. Integrate changelog generation into the CI pipeline (e.g., `git-cliff` or `conventional-commits`).

---

## Finding OPS-05 — Flutter SDK Version Not Pinned
**Severity: MEDIUM**

`pubspec.yaml` specifies `environment: sdk: '>=3.4.0 <4.0.0'` but the Flutter SDK itself is not pinned. Different developers (or CI machines) running different Flutter versions may produce different build outputs or encounter different analyzer warnings.

**The `flutter analyze` run took 116.9 seconds**, which is unusual — likely due to first-run package resolution. This suggests no `.dart_tool/` cache is committed (correct) but also no pinned Flutter version.

**Required Fix:**
1. Create `.fvmrc` (Flutter Version Manager) or `.tool-versions` (asdf):
```json
// .fvmrc
{
  "flutter": "3.22.3"
}
```
2. Update CI/CD to use the pinned version:
```yaml
- uses: subosito/flutter-action@v2
  with:
    flutter-version-file: .fvmrc
```

---

## Finding OPS-06 — No Production Monitoring or Alerting
**Severity: MEDIUM**

There is no runtime monitoring for production. For an app with background services (foreground service, alarm manager, boot receiver), silent failures in production are a real risk. Without monitoring:

- A Kotlin exception in `AuraSpeechChannel` will silently drop the speech session
- A crash in `notificationTapBackground` isolate will lose a notification action
- Database corruption will manifest as blank screens with no developer awareness

**Required Fix (After crash reporting from REL-02 is implemented):**
1. Add `FirebasePerformance` traces for the capture pipeline latency (speech → LLM → DB write)
2. Set up Crashlytics alerts in Firebase Console for new crash rates > 1%
3. Add a non-fatal error log for every `PlatformException` from native channels:
```dart
FirebaseCrashlytics.instance.recordError(e, s, reason: 'SpeechChannel error', fatal: false);
```
