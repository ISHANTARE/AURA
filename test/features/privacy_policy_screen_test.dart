import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:aura/features/settings/presentation/screens/privacy_policy_screen.dart';

void main() {
  testWidgets('shows the whole bundled policy as plain text', (tester) async {
    GoogleFonts.config.allowRuntimeFetching = false;
    tester.view
      ..physicalSize = const Size(1200, 12000)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);

    // Reading a bundled file needs the real event loop.
    await tester.runAsync(() async {
      await tester
          .pumpWidget(const MaterialApp(home: PrivacyPolicyScreen()));
      await Future<void>.delayed(const Duration(milliseconds: 200));
    });
    await tester.pump();

    final text = tester
        .widgetList<Text>(find.byType(Text))
        .map((t) => t.data ?? '')
        .join('\n');
    expect(text, contains('Your voice'));
    expect(text, contains('AI processing'));
    expect(text, contains('Contact'));
    expect(text, contains('Microphone: Voice capture'));
    expect(text, isNot(matches(RegExp(r'\*\*|\]\(|^[#|>]', multiLine: true))));
    // Notes for the project owner do not belong in the app.
    expect(text, isNot(contains('K-')));
  });
}
