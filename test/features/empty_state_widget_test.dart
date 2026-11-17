import 'package:aura/core/widgets/empty_state.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons/lucide_icons.dart';

void main() {
  group('AuraEmptyState Widget Tests', () {
    testWidgets('renders title and subtitle correctly', (WidgetTester tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: AuraEmptyState(
              title: 'No Items Found',
              subtitle: 'Tap the orb or speak to capture new items.',
              icon: LucideIcons.inbox,
            ),
          ),
        ),
      );

      expect(find.text('No Items Found'), findsOneWidget);
      expect(find.text('Tap the orb or speak to capture new items.'), findsOneWidget);
      expect(find.byIcon(LucideIcons.inbox), findsOneWidget);
    });

    testWidgets('renders action button and triggers callback on tap', (WidgetTester tester) async {
      bool actionTriggered = false;

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: AuraEmptyState(
              title: 'Empty State',
              subtitle: 'Sub text',
              actionLabel: 'Create Item',
              onAction: () => actionTriggered = true,
            ),
          ),
        ),
      );

      expect(find.text('Create Item'), findsOneWidget);
      await tester.tap(find.text('Create Item'));
      await tester.pump();

      expect(actionTriggered, isTrue);
    });
  });
}

