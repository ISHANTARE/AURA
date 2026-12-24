import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:aura/features/onboarding/presentation/screens/onboarding_screen.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  group('OnboardingScreen Widget Tests', () {
    testWidgets('renders initial welcome screen with AURA title and Get Started button',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: OnboardingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('AURA'), findsOneWidget);
      expect(find.text('AI-Unified Reality Assistant'), findsOneWidget);
      expect(find.text('What should AURA call you?'), findsOneWidget);
      expect(find.text('GET STARTED →'), findsOneWidget);
    });

    testWidgets('validates name input before advancing to permissions slide',
        (tester) async {
      await tester.pumpWidget(
        const ProviderScope(
          child: MaterialApp(
            home: OnboardingScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Tap GET STARTED with empty name -> should show error
      final getStartedButton = find.text('GET STARTED →');
      await tester.tap(getStartedButton);
      await tester.pumpAndSettle();

      expect(
        find.text('Please enter your name to continue'),
        findsOneWidget,
      );

      // Now enter valid name
      final textField = find.byType(TextField);
      await tester.enterText(textField, 'Ishan');
      await tester.tap(getStartedButton);
      await tester.pumpAndSettle();

      // Should advance to slide 2 (Permissions for AURA)
      expect(find.text('Permissions for AURA'), findsOneWidget);

      // The policy can be read before granting anything.
      expect(find.text('Privacy policy'), findsOneWidget);
    });
  });
}
