import 'package:aura/features/items/domain/recurrence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  final thursday = DateTime(2026, 12, 24, 17, 30);

  group('reading a stored rule', () {
    test('knows every form that was ever saved', () {
      expect(Recurrence.parse('daily'), Recurrence.daily);
      expect(Recurrence.parse('DAYS:1,3,5')!.weekdays, {1, 3, 5});
      expect(Recurrence.parse('MONTHLY:31')!.dayOfMonth, 31);
      expect(Recurrence.parse('weekly', anchor: thursday)!.weekdays, {4});
      expect(Recurrence.parse('monthly', anchor: thursday)!.dayOfMonth, 24);
    });

    test('anything unknown does not repeat', () {
      for (final rule in [
        null,
        '',
        'custom',
        'DAYS:',
        'DAYS:0,9',
        'MONTHLY:40',
        'SPECIFIC_DATE:2026-12-24',
      ]) {
        expect(Recurrence.parse(rule, anchor: thursday), isNull, reason: rule);
      }
    });

    test('survives a round trip', () {
      for (final rule in ['daily', 'DAYS:2,4', 'MONTHLY:15']) {
        expect(Recurrence.parse(rule)!.toRule(), rule);
      }
    });
  });

  group('finding occurrences', () {
    test('every week means the same weekday, not every day', () {
      final weekly = Recurrence.parse('weekly', anchor: thursday)!;

      expect(
        weekly.firstFrom(thursday.add(const Duration(minutes: 1)),
            time: thursday),
        DateTime(2026, 12, 31, 17, 30),
      );
    });

    test('counts an occurrence at exactly the given moment', () {
      expect(Recurrence.daily.firstFrom(thursday, time: thursday), thursday);
      expect(Recurrence.daily.lastUntil(thursday, time: thursday), thursday);
    });

    test('day 31 falls on the last day of a short month', () {
      final monthly = Recurrence.monthly(31);

      expect(
        monthly.firstFrom(DateTime(2027, 2, 1), time: thursday),
        DateTime(2027, 2, 28, 17, 30),
      );
      expect(
        monthly.firstFrom(DateTime(2027, 3, 1), time: thursday),
        DateTime(2027, 3, 31, 17, 30),
      );
    });

    test('looks back over the end of a year', () {
      final monday = Recurrence.weekly([1]);

      expect(
        monday.lastUntil(DateTime(2027, 1, 2), time: thursday),
        DateTime(2026, 12, 28, 17, 30),
      );
    });
  });

  test('another date moves the day that it was on', () {
    /// Friday, 25 December 2026.
    final friday = DateTime(2026, 12, 25);
    final saturday = DateTime(2026, 12, 26);
    Recurrence moved(Recurrence rule) => rule.moved(friday, saturday);
    expect(moved(Recurrence.weekly([5])), Recurrence.weekly([6]));
    expect(moved(Recurrence.weekly([1, 3, 5])), Recurrence.weekly([1, 3, 6]));
    expect(moved(Recurrence.weekly([5, 6])), Recurrence.weekly([5, 6]),
        reason: 'it falls on that day anyway');
    expect(moved(Recurrence.daily), Recurrence.daily);
    expect(moved(Recurrence.monthly(25)), Recurrence.monthly(26));
  });

  test('names the common sets of days', () {
    expect(Recurrence.daily.label, 'Every day');
    expect(Recurrence.weekly([1, 2, 3, 4, 5]).label, 'Weekdays');
    expect(Recurrence.weekly([7, 6]).label, 'Weekends');
    expect(Recurrence.weekly([3, 1]).label, 'Mon, Wed');
  });
}
