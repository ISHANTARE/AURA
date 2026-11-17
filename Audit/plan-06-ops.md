# Implementation Plan 06 — Operational Readiness

<!-- Maps to findings: OPS-01 through OPS-06 -->
<!-- Estimated effort: 3 days -->

---

## Task OPS-T1: Fix Release Signing (Critical)
See [Plan 01 — Task AQ-T1](./plan-01-architecture.md). Same fix, highest priority.

---

## Task OPS-T2: Write and Publish Privacy Policy
**Priority: HIGH | Effort: 3h | Owner: Product**

AURA has strong privacy properties (all local, no telemetry). This needs to be documented clearly.

### Steps
1. Create `docs/privacy-policy.md`:

```markdown
# AURA Privacy Policy
Last updated: [Date]

## Data We Collect
AURA does not transmit any personal data to the developer.

## Data Stored on Your Device
- Tasks, reminders, notes, and alarms are stored in an encrypted local SQLite database on your device.
- Your AI provider API key is stored using Android Keystore encryption.
- Voice audio is processed entirely on-device using Android's SpeechRecognizer API. No audio is transmitted to the developer.

## Third-Party AI Providers
When you configure an AI provider (e.g., Google Gemini, OpenRouter), your voice transcripts are sent to that provider's API for processing. These transmissions are governed by the respective provider's privacy policy:
- Google Gemini: https://policies.google.com/privacy
- OpenRouter: https://openrouter.ai/privacy

## Data Sharing
We do not sell, trade, or share your personal data with any third parties.

## Data Deletion
You can delete all app data at any time from Settings > Data & Storage > Reset All Data.

## Contact
For privacy inquiries: [your email]
```

2. Host at a public URL:
   - **Option A:** GitHub Pages (`https://ISHANTARE.github.io/AURA/privacy`)
   - **Option B:** Notion public page
   - **Option C:** Simple HTML file on any static host

3. Link in `OnboardingScreen` (first step, small text link: "Privacy Policy"):
   ```dart
   GestureDetector(
     onTap: () => launchUrl(Uri.parse('https://your-privacy-policy-url')),
     child: Text(
       'Privacy Policy',
       style: TextStyle(
         decoration: TextDecoration.underline,
         color: Theme.of(context).colorScheme.primary,
       ),
     ),
   )
   ```

4. Link in `SettingsScreen` > About section.

### Definition of Done
- [ ] `docs/privacy-policy.md` written and reviewed
- [ ] Hosted at a public URL
- [ ] Linked from onboarding step 1
- [ ] Linked from Settings > About

---

## Task OPS-T3: Set Up Beta Distribution Pipeline
**Priority: HIGH | Effort: 1 day | Owner: DevOps**

### Recommended: Firebase App Distribution

1. Install Firebase CLI:
   ```bash
   npm install -g firebase-tools
   firebase login
   firebase use --add  # Select your project
   ```

2. Add distribution step to GitHub Actions (`.github/workflows/distribute.yml`):
   ```yaml
   name: Beta Distribution
   on:
     push:
       tags:
         - 'v*'  # Trigger on version tags
   
   jobs:
     distribute:
       name: Build & Distribute Beta APK
       runs-on: ubuntu-latest
       steps:
         - uses: actions/checkout@v4
   
         - uses: subosito/flutter-action@v2
           with:
             flutter-version: '3.22.3'
   
         - name: Install dependencies
           run: flutter pub get
   
         - name: Build release APK
           run: flutter build apk --release
             --dart-define=LLM_API_KEY=${{ secrets.BETA_LLM_API_KEY }}
   
         - name: Distribute to Firebase
           uses: wzieba/Firebase-Distribution-Github-Action@v1
           with:
             appId: ${{ secrets.FIREBASE_APP_ID }}
             serviceCredentialsFileContent: ${{ secrets.FIREBASE_SERVICE_ACCOUNT }}
             groups: beta-testers
             file: build/app/outputs/flutter-apk/app-release.apk
             releaseNotes: "Version ${{ github.ref_name }} — See CHANGELOG.md"
   ```

3. Add GitHub Actions secrets:
   - `FIREBASE_APP_ID`: From Firebase Console > Project Settings > General > Your Apps
   - `FIREBASE_SERVICE_ACCOUNT`: JSON key from Firebase IAM service account
   - `BETA_LLM_API_KEY`: A quota-limited Gemini API key for beta testers

4. Invite testers to Firebase App Distribution group.

### Definition of Done
- [ ] Firebase App Distribution configured
- [ ] GitHub Actions workflow triggers on version tags
- [ ] At least one test APK successfully distributed to a tester email
- [ ] Testers can install the APK without side-loading warnings (Google Play Protect warning is normal for non-Play APKs)

---

## Task OPS-T4: Create CHANGELOG and Git Tagging Convention
**Priority: MEDIUM | Effort: 2h | Owner: Developer**

### Steps
1. Create `CHANGELOG.md`:
   ```markdown
   # AURA Changelog
   
   All notable changes are documented here.
   Format: [Keep a Changelog](https://keepachangelog.com/en/1.1.0/)
   
   ## [Unreleased]
   
   ## [2.1.1] - 2026-10-20
   ### Added
   - Voice capture with dual-engine Flutter architecture
   - Google Gemini / OpenRouter / Groq / Local LLM AI intent extraction
   - Drift SQLite v4 schema with WAL mode
   - Morning briefing screen
   - Floating canvas orb overlay service
   - Quick Settings tile
   - Share-to-AURA target with ML Kit OCR
   - Notification DND replay
   - Offline queue with automatic retry
   - 81-test verified suite
   
   ## [2.1.0] - Earlier rebuild phases
   ### Forensic rebuild from ground up
   ```

2. Tag the current release:
   ```bash
   git tag v2.1.1 -m "Beta release — AURA v2.1.1"
   git push origin v2.1.1
   ```

3. Document the convention in `CONTRIBUTING.md`:
   ```
   Version format: MAJOR.MINOR.PATCH+BUILD
   - MAJOR: Breaking architecture changes
   - MINOR: New features
   - PATCH: Bug fixes
   - BUILD: Android versionCode (auto-incremented by Flutter)
   ```

### Definition of Done
- [ ] `CHANGELOG.md` created with current version entries
- [ ] `v2.1.1` tag pushed to GitHub
- [ ] Version convention documented

---

## Task OPS-T5: Pin Flutter SDK Version
**Priority: MEDIUM | Effort: 30min | Owner: DevOps**

### Steps
1. Install FVM: `dart pub global activate fvm`
2. Set Flutter version:
   ```bash
   fvm install 3.22.3
   fvm use 3.22.3
   ```
   This creates `.fvmrc` in the project root.

3. Update `.gitignore` to exclude FVM local files but commit `.fvmrc`:
   ```gitignore
   # FVM (commit .fvmrc, ignore local cache)
   .fvm/flutter_sdk
   ```

4. Update CI `subosito/flutter-action` to use FVM version:
   ```yaml
   - uses: subosito/flutter-action@v2
     with:
       flutter-version-file: .fvmrc
   ```

5. Add to README developer setup instructions:
   ```markdown
   ## Setup
   1. Install FVM: `dart pub global activate fvm`
   2. Install Flutter: `fvm install`
   3. Run: `fvm flutter pub get`
   ```

### Definition of Done
- [ ] `.fvmrc` committed to repo
- [ ] All developers using FVM for consistent Flutter version
- [ ] CI using pinned Flutter version
