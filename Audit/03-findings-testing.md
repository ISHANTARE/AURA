# Part 03 — Testing & QA Findings

<!-- Live test run result: flutter test → 81/81 passed (2026-10-20) -->
<!-- flutter analyze → No issues found (2026-10-20) -->

---

## LIVE RESULTS

```
flutter analyze  →  No issues found! (ran in 116.9s)
flutter test     →  All 81 tests passed!
```

Both commands pass cleanly as of audit date.

---

## Finding TST-01 — No Integration Test Harness
**Severity: CRITICAL (Release Blocker)**

There are no files under `integration_test/`. The `integration_test` package is not in `pubspec.yaml`. This means there is no automated end-to-end validation of:

- The voice capture flow (microphone → speech → LLM → DB write → notification scheduled)
- Notification tap → deep link routing to `TaskDetailScreen`
- The onboarding wizard completing and unlocking gated routes
- Share-to-AURA payload processing end-to-end

**Impact:** All end-to-end flows are manually tested only. Regressions introduced during feature development will not be caught until a human tester finds them.

**Required Fix:**
1. Add `integration_test: ^1.0.0` to `dev_dependencies`.
2. Create `integration_test/app_test.dart` with the following critical path flows:
   - Onboarding completion flow
   - AI capture flow (mock LLM endpoint via dio interceptor or http override)
   - Task creation → notification scheduled verification
   - Notification deep link routing

---

## Finding TST-02 — Zero Widget Tests for Primary Feature Screens
**Severity: CRITICAL (Release Blocker)**

The only widget test is `test/widget_test.dart` which runs a smoke test verifying the app renders and the bottom nav shows 5 tabs. There are no widget tests for:

| Screen | Tested? |
|---|---|
| `HomeScreen` / `BentoGrid` | No |
| `CaptureOverlay` (voice UI) | No |
| `TaskDetailScreen` | No |
| `WorkspaceDetailScreen` | No |
| `AlarmsScreen` | No |
| `OnboardingScreen` (5-step wizard) | No |
| `SettingsScreen` | No |
| `MorningBriefingScreen` | No |
| `NotesScreen` | No |

**Impact:** Any UI regression in any primary screen goes undetected until manual testing.

**Required Fix (Priority order):**
1. `CaptureOverlayScreen` — highest risk, most complex state machine
2. `OnboardingScreen` — critical path, broken onboarding blocks all gated routes
3. `TaskDetailScreen` — most frequently used after capture
4. `HomeScreen` — visible on every launch

---

## Finding TST-03 — No Test Coverage Measurement
**Severity: HIGH**

The testing strategy document defines coverage targets (85% domain, 80% services, etc.) but there is no tooling to measure actual coverage. There is no `dart test --coverage` step, no LCOV report, and no coverage badge or threshold in CI.

**Impact:** Coverage targets are aspirational but unmeasured — they may not be met.

**Required Fix:**
```bash
# Measure coverage
flutter test --coverage
genhtml coverage/lcov.info -o coverage/html

# Add to CI pipeline
dart pub global activate coverage
dart pub global run coverage:format_coverage \
  --lcov --in=coverage --out=coverage/lcov.info \
  --packages=.dart_tool/package_config.json --report-on=lib
```

---

## Finding TST-04 — No Golden / Screenshot Tests
**Severity: MEDIUM**

No golden tests exist for the UI design system components (BentoGrid, OrbVisualizer, BriefingCard). Visual regressions to these premium UI components cannot be caught automatically.

**Impact:** A font version bump or theme change could silently corrupt the visual design.

**Required Fix:** Add golden tests for the 3-5 most visually distinctive widgets using `flutter_test`'s `matchesGoldenFile` API. Run golden updates in CI with `--update-goldens` flag and review diffs in PRs.

---

## Finding TST-05 — No Concurrency / Multi-Engine Database Tests
**Severity: MEDIUM**

The dual-engine Flutter architecture means two Dart isolates can access the Drift SQLite database simultaneously (the main engine and the cached capture/share engine). Drift uses WAL mode which supports concurrent readers, but concurrent writers still serialize. There are no tests for:

- Simultaneous write from capture engine and read from main engine
- Database access during the brief window when both engines are initializing on cold start
- SharedPreferences race condition between `notificationTapBackground` isolate and the main isolate

**Required Fix:** Add concurrency tests using `dart:isolate` or Dart `async`/`await` with deliberate interleavings to verify Drift WAL handles the multi-engine scenario correctly.

---

## Finding TST-06 — No CI Pipeline Running Tests
**Severity: HIGH**

There is no `.github/workflows/`, no `Makefile`, and no CI configuration detected. Tests are run manually by developers. This means:

- A commit that breaks `flutter analyze` or `flutter test` can be pushed undetected
- There is no green/red status badge to verify the test suite is passing before releasing

**Required Fix (GitHub Actions example):**
```yaml
# .github/workflows/ci.yml
name: CI
on: [push, pull_request]
jobs:
  test:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: subosito/flutter-action@v2
        with:
          flutter-version: '3.22.x'
      - run: flutter pub get
      - run: flutter analyze
      - run: flutter test --coverage
      - uses: coverallsapp/github-action@v2
```
