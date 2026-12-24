import 'package:aura/core/time/clock.dart';
import 'package:aura/core/widgets/layout.dart';
import 'package:aura/features/alarms/presentation/alarms_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('a list that cannot be loaded says so', (tester) async {
    await tester.pumpWidget(MaterialApp(
      home: Live<int>(AsyncError(StateError('broken'), StackTrace.empty),
          builder: (value) => Text('$value')),
    ));
    expect(tester.takeException(), isNull);
    expect(find.text('This could not be loaded'), findsOneWidget);
  });

  testWidgets('a later error keeps what was there', (tester) async {
    final value = AsyncError<int>(StateError('broken'), StackTrace.empty)
        // ignore: invalid_use_of_internal_member
        .copyWithPrevious(const AsyncData(7));
    await tester.pumpWidget(MaterialApp(
        home: Live<int>(value, builder: (value) => Text('$value'))));
    expect(find.text('7'), findsOneWidget);
  });

  test('says how long it is until an alarm', () {
    final now = DateTime(2026, 12, 24, 6, 50);
    for (final (until, text) in [
      (DateTime(2026, 12, 24, 7, 5), '15 min'),
      (DateTime(2026, 12, 24, 14, 10), '7 h 20 min'),
      (DateTime(2026, 12, 25, 6, 50), '24 h'),
      (DateTime(2026, 12, 25, 19), '36 h'),
      (DateTime(2026, 12, 26, 19), '2 days'),
      (DateTime(2026, 12, 28, 1), '4 days'),
    ]) {
      expect(duration(until, now), text);
    }
  });

  testWidgets('the clock goes on beside another app', (tester) async {
    final container = ProviderContainer();
    final start = container.read(nowProvider);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
    await tester.pump(const Duration(minutes: 2));
    expect(identical(container.read(nowProvider), start), isFalse);
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    container.dispose();
  });
}
