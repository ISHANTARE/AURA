import 'dart:ui';

import 'package:intl/intl.dart';

/// AURA speaks English. The region decides how a calendar starts its week and
/// in which order a date is typed. The first one is for all other languages.
const appLocales = [
  Locale('en', 'GB'),
  Locale('en', 'US'),
  Locale('en', 'IN'),
  Locale('en', 'AU'),
  Locale('en', 'CA'),
  Locale('en', 'IE'),
  Locale('en', 'NZ'),
  Locale('en', 'SG'),
  Locale('en', 'ZA'),
];

/// A [day] from [TimeText.day], for the middle of a sentence.
String inSentence(String day) => switch (day) {
      'Today' || 'Tomorrow' || 'Yesterday' => day.toLowerCase(),
      _ => day,
    };

/// Times in the user's own clock: "17:30" or "5:30 PM".
class TimeText {
  const TimeText({required this.use24Hour});

  final bool use24Hour;

  String time(DateTime t) =>
      DateFormat(use24Hour ? 'HH:mm' : 'h:mm a').format(t);

  /// "Today", "Tomorrow", "Yesterday", "Fri, 25 Dec" or, if it is more than
  /// half a year away, "Sat, 25 Dec 2027".
  String day(DateTime t, {required DateTime now}) {
    final days = DateTime.utc(t.year, t.month, t.day)
        .difference(DateTime.utc(now.year, now.month, now.day))
        .inDays;
    return switch (days) {
      0 => 'Today',
      1 => 'Tomorrow',
      -1 => 'Yesterday',
      _ => DateFormat(days.abs() < 183 ? 'EEE, d MMM' : 'EEE, d MMM yyyy')
          .format(t),
    };
  }

  /// "Today, 17:30", or only the day if [allDay].
  String dayAndTime(DateTime t, {required DateTime now, bool allDay = false}) =>
      allDay ? day(t, now: now) : '${day(t, now: now)}, ${time(t)}';
}
