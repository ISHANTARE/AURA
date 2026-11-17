# Implementation Plan 03 — Testing & QA

<!-- Maps to findings: TST-01 through TST-06 -->
<!-- Estimated effort: 10 days -->

---

## Task TST-T1: Bootstrap Integration Test Harness
**Priority: CRITICAL | Effort: 1 day | Owner: Flutter/QA**

### Steps
1. Add to `pubspec.yaml` dev_dependencies:
   ```yaml
   dev_dependencies:
     integration_test:
       sdk: flutter
     flutter_driver:
       sdk: flutter
   ```
2. Create directory structure:
   ```
   integration_test/
   ├── app_test.dart          # Test suite runner
   ├── flows/
   │   ├── onboarding_flow_test.dart
   │   ├── capture_flow_test.dart
   │   └── task_detail_flow_test.dart
   └── helpers/
       ├── app_driver.dart    # Test helper to launch app
       └── mock_llm.dart      # HTTP override for LLM responses
   ```
3. Create `integration_test/app_test.dart`:
   ```dart
   import 'package:flutter_test/flutter_test.dart';
   import 'package:integration_test/integration_test.dart';
   import 'package:aura/main.dart' as app;
   
   void main() {
     IntegrationTestWidgetsFlutterBinding.ensureInitialized();
   
     group('AURA Integration Tests', () {
       testWidgets('App launches and reaches home screen', (tester) async {
         app.main();
         await tester.pumpAndSettle();
         // Verify home or onboarding is shown
         expect(find.byType(MaterialApp), findsOneWidget);
       });
     });
   }
   ```
4. Run on device: `flutter test integration_test/app_test.dart`

### Definition of Done
- [ ] `integration_test/` directory exists
- [ ] At least one integration test runs on a physical device
- [ ] `flutter test integration_test/` exits with code 0

---

## Task TST-T2: Write Widget Tests for CaptureOverlay Screen
**Priority: CRITICAL | Effort: 2 days | Owner: Flutter/QA**

CaptureOverlay is the most complex and most user-critical screen.

### Steps
1. Create `test/widget/capture_overlay_test.dart`:
   ```dart
   import 'package:flutter_test/flutter_test.dart';
   import 'package:flutter_riverpod/flutter_riverpod.dart';
   import 'package:mockito/mockito.dart';
   
   void main() {
     group('CaptureOverlay Widget', () {
       testWidgets('shows idle mic button in ready state', (tester) async {
         await tester.pumpWidget(
           ProviderScope(
             overrides: [
               captureProvider.overrideWith((_) => MockCaptureNotifier()),
             ],
             child: const MaterialApp(home: CaptureOverlayScreen()),
           ),
         );
         expect(find.byKey(const Key('mic_button')), findsOneWidget);
       });
   
       testWidgets('shows waveform when listening state', (tester) async {
         // Override captureProvider to emit listening state
         await tester.pumpWidget(/* ... */);
         await tester.tap(find.byKey(const Key('mic_button')));
         await tester.pump();
         expect(find.byKey(const Key('audio_waveform')), findsOneWidget);
       });
   
       testWidgets('shows confirmation card after transcript received', (tester) async {
         // Override to emit CaptureState with transcript and extracted result
         await tester.pumpWidget(/* ... */);
         expect(find.byKey(const Key('confirmation_card')), findsOneWidget);
         expect(find.text('Create Task: '), findsOneWidget);
       });
   
       testWidgets('tapping confirm calls execute action', (tester) async {
         final mockExecute = MockExecuteAiActionUseCase();
         // Verify use case is called on confirm tap
       });
     });
   }
   ```
2. Add meaningful `Key` values to all interactive elements in `CaptureOverlayScreen` (mic button, waveform, confirmation card, confirm/cancel buttons).
3. Run: `flutter test test/widget/capture_overlay_test.dart`

### Definition of Done
- [ ] 4+ widget tests for CaptureOverlay
- [ ] All test states covered: ready, listening, processing, confirmed, error
- [ ] Keys added to all interactive elements

---

## Task TST-T3: Write Widget Tests for OnboardingScreen
**Priority: CRITICAL | Effort: 1.5 days | Owner: Flutter/QA**

### Steps
1. Create `test/widget/onboarding_screen_test.dart`:
   ```dart
   void main() {
     group('OnboardingScreen', () {
       testWidgets('renders first step on first launch', (tester) async {
         await tester.pumpWidget(/* ProviderScope with fresh SharedPreferences */);
         expect(find.byKey(const Key('onboarding_step_1')), findsOneWidget);
       });
   
       testWidgets('navigates to step 2 on Next tap', (tester) async { /* */ });
   
       testWidgets('completing all steps sets onboarding_complete=true', (tester) async {
         // Go through all 5 steps
         // Verify SharedPreferences['onboarding_complete'] == true
         // Verify router redirects to home
       });
   
       testWidgets('skipping API key step shows AI limited banner', (tester) async { /* */ });
     });
   }
   ```

### Definition of Done
- [ ] 5+ widget tests covering all 5 onboarding steps
- [ ] Routing to home after completion verified
- [ ] API key skip + banner behavior verified

---

## Task TST-T4: Set Up Coverage Measurement
**Priority: HIGH | Effort: 4h | Owner: Flutter/DevOps**

### Steps
1. Run coverage: `flutter test --coverage`
2. Install LCOV: On Windows, use WSL or install via `choco install lcov`
3. Generate HTML report:
   ```bash
   genhtml coverage/lcov.info -o coverage/html --ignore-errors source
   ```
4. Open `coverage/html/index.html` and identify files below threshold:
   - `domain/usecases/` → target 85%
   - `domain/services/` → target 80%
5. Add coverage step to CI (see TST-T6).
6. Add `.lcov` to `.gitignore`.

### Definition of Done
- [ ] `flutter test --coverage` produces `coverage/lcov.info`
- [ ] HTML report generated and reviewed
- [ ] Coverage targets documented vs. actual

---

## Task TST-T5: Add Golden Tests for Design System
**Priority: MEDIUM | Effort: 1 day | Owner: Flutter**

### Steps
1. Create `test/golden/` directory.
2. Add golden tests for key components:
   ```dart
   testWidgets('BentoGrid renders correct layout', (tester) async {
     await tester.pumpWidget(/* BentoGrid with mock data */);
     await expectLater(
       find.byType(BentoGrid),
       matchesGoldenFile('goldens/bento_grid.png'),
     );
   });
   ```
3. Generate initial goldens: `flutter test --update-goldens`
4. Commit the `test/golden/goldens/` directory.

### Definition of Done
- [ ] 3+ golden tests for primary design components
- [ ] Golden files committed to repo
- [ ] CI fails on golden mismatch

---

## Task TST-T6: Set Up GitHub Actions CI
**Priority: HIGH | Effort: 4h | Owner: DevOps**

### Steps
1. Create `.github/workflows/ci.yml`:
   ```yaml
   name: CI
   on:
     push:
       branches: [main, develop]
     pull_request:
       branches: [main]
   
   jobs:
     test:
       name: Analyze & Test
       runs-on: ubuntu-latest
       steps:
         - name: Checkout
           uses: actions/checkout@v4
   
         - name: Setup Flutter
           uses: subosito/flutter-action@v2
           with:
             flutter-version: '3.22.3'
             channel: 'stable'
             cache: true
   
         - name: Install dependencies
           run: flutter pub get
   
         - name: Analyze
           run: flutter analyze --no-pub
   
         - name: Run unit tests
           run: flutter test --coverage
   
         - name: Check coverage threshold
           run: |
             COVERAGE=$(dart run coverage:check_coverage \
               --min-coverage 70 \
               --file coverage/lcov.info)
             echo "Coverage: $COVERAGE"
   ```
2. Add status badge to `README.md`:
   ```markdown
   [![CI](https://github.com/ISHANTARE/AURA/actions/workflows/ci.yml/badge.svg)](...)
   ```

### Definition of Done
- [ ] CI workflow created and passing on main branch
- [ ] `flutter analyze` and `flutter test` run on every push/PR
- [ ] Status badge visible in README
