import 'package:aura/core/time/time_text.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  const text = TimeText(use24Hour: true);
  final now = DateTime(2026, 12, 25, 9);

  test('a day has its weekday, and its year only if it is far away', () {
    String day(int y, int m, int d) => text.day(DateTime(y, m, d), now: now);
    expect(day(2026, 12, 25), 'Today');
    expect(day(2026, 12, 26), 'Tomorrow');
    expect(day(2026, 12, 24), 'Yesterday');
    expect(day(2026, 12, 28), 'Mon, 28 Dec');
    // "Next Friday" in the last week of the year.
    expect(day(2027, 1, 1), 'Fri, 1 Jan');
    expect(day(2027, 12, 25), 'Sat, 25 Dec 2027');
    expect(day(2026, 1, 5), 'Mon, 5 Jan 2026');
  });
}
