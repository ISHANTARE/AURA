/// How often an item repeats: on chosen weekdays, or once a month.
///
/// Stored in `items.recurrence_rule` as `daily`, `DAYS:1,3,5` (1 is Monday)
/// or `MONTHLY:31`. Anything else means that the item does not repeat.
class Recurrence {
  const Recurrence._(this.weekdays, this.dayOfMonth);

  static const Recurrence daily = Recurrence._({1, 2, 3, 4, 5, 6, 7}, null);

  factory Recurrence.weekly(Iterable<int> days) {
    final valid = days.where((d) => d >= 1 && d <= 7).toSet();
    if (valid.isEmpty) throw ArgumentError.value(days, 'days');
    return Recurrence._(valid, null);
  }

  /// In months that are too short, the last day counts.
  factory Recurrence.monthly(int day) {
    RangeError.checkValueInInterval(day, 1, 31, 'day');
    return Recurrence._(const {}, day);
  }

  /// Weekdays as in [DateTime.weekday]. Empty for a monthly rule.
  final Set<int> weekdays;
  final int? dayOfMonth;

  bool get isDaily => weekdays.length == 7;

  /// Reads a stored rule. [anchor], the time of the item, completes the older
  /// rules `weekly` and `monthly`, which do not name a day.
  static Recurrence? parse(String? rule, {DateTime? anchor}) {
    final text = rule?.trim().toUpperCase() ?? '';
    if (text == 'DAILY') return daily;
    if (text.startsWith('DAYS:')) {
      final days = text
          .substring(5)
          .split(',')
          .map((d) => int.tryParse(d.trim()))
          .whereType<int>()
          .where((d) => d >= 1 && d <= 7);
      return days.isEmpty ? null : Recurrence.weekly(days);
    }
    if (text.startsWith('MONTHLY:')) {
      final day = int.tryParse(text.substring(8).trim());
      return day == null || day < 1 || day > 31
          ? null
          : Recurrence.monthly(day);
    }
    if (anchor == null) return null;
    if (text == 'WEEKLY') return Recurrence.weekly([anchor.weekday]);
    if (text == 'MONTHLY') return Recurrence.monthly(anchor.day);
    return null;
  }

  String toRule() {
    if (dayOfMonth != null) return 'MONTHLY:$dayOfMonth';
    if (isDaily) return 'daily';
    return 'DAYS:${(weekdays.toList()..sort()).join(',')}';
  }

  /// Whether the rule falls on the calendar day of [day].
  bool includes(DateTime day) {
    final monthly = dayOfMonth;
    if (monthly == null) return weekdays.contains(day.weekday);
    final lastDay = DateTime(day.year, day.month + 1, 0).day;
    return day.day == (monthly > lastDay ? lastDay : monthly);
  }

  /// The rule after its occurrence on the day of [from] was moved to the day
  /// of [to]. A day outside the rule would never come up again.
  Recurrence moved(DateTime? from, DateTime to) {
    if (includes(to)) return this;
    if (dayOfMonth != null) return Recurrence.monthly(to.day);
    return Recurrence.weekly({
      ...weekdays.where((day) => day != from?.weekday),
      to.weekday,
    });
  }

  /// The first occurrence at or after [from], at the time of day of [time].
  DateTime firstFrom(DateTime from, {required DateTime time}) =>
      _search(from, time, 1);

  /// The last occurrence at or before [to], at the time of day of [time].
  DateTime lastUntil(DateTime to, {required DateTime time}) =>
      _search(to, time, -1);

  DateTime _search(DateTime from, DateTime time, int step) {
    // No rule skips more than a month, so this always finds a day.
    for (var i = 0; i <= 62; i++) {
      final day = DateTime(
          from.year, from.month, from.day + i * step, time.hour, time.minute);
      if (!includes(day)) continue;
      if (step > 0 ? !day.isBefore(from) : !day.isAfter(from)) return day;
    }
    throw StateError('No occurrence of ${toRule()} near $from');
  }

  static const _names = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  /// For the user: "Every day", "Weekdays", "Mon, Wed", "Monthly on day 31".
  String get label {
    if (dayOfMonth != null) return 'Monthly on day $dayOfMonth';
    if (isDaily) return 'Every day';
    final days = weekdays.toList()..sort();
    if (days.join() == '12345') return 'Weekdays';
    if (days.join() == '67') return 'Weekends';
    return days.map((d) => _names[d - 1]).join(', ');
  }

  @override
  bool operator ==(Object other) =>
      other is Recurrence && other.toRule() == toRule();

  @override
  int get hashCode => toRule().hashCode;

  @override
  String toString() => 'Recurrence(${toRule()})';
}
