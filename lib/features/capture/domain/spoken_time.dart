import '../../items/domain/item_service.dart';
import '../../items/domain/item_time.dart';
import '../../items/domain/recurrence.dart';

final _compiled = <String, RegExp>{};

/// Compiling these patterns takes much longer than using them, so each is
/// kept. Only for patterns that do not depend on what the user said.
RegExp caseless(String pattern) =>
    _compiled[pattern] ??= RegExp(pattern, caseSensitive: false);

const _dayNames = 'monday|tuesday|wednesday|thursday|friday|saturday|sunday';
const _shortDays = 'mon|tues?|wed|thu(?:rs?)?|fri|sat|sun';
const _anyDay = '(?:$_dayNames|$_shortDays)';
const _parts = '(?:early |late )?(morning|afternoon|evening|night)';
const _months = 'jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|'
    'july?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|'
    'dec(?:ember)?';
const _numbers = {
  'a': 1,
  'an': 1,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'fifteen': 15,
  'twenty': 20,
  'thirty': 30,
  'forty five': 45,
  'forty-five': 45,
};
final _words = _numbers.keys.join('|');
final _count = '(\\d{1,3}|$_words)';
const _hour =
    '(\\d{1,2}|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)';
const _half = r"([ap])\.? ?m\b\.?";
const _ordinal = r'(\d{1,2})(?:st|nd|rd|th)';
const _before = '(?:at |by |before |after |around |about |from |until |till )';
const _minuteWords = 'fifteen|thirty|forty[- ]five';

/// What a number counts if it is no time.
const _units = '(?:%|star|min|hour|hr|day|week|month|year|people|person|times|'
    'kg|km|rs|rupee|dollar|percent)';

/// Marks a place in the sentence where something was understood.
const gap = '\u0000';

/// Nothing follows that a number could count.
const _end = '(?=\\s*(?:\$|$gap|[,;!?]|\\.(?!\\d)))';
const _pause =
    '(?=\\s*(?:\$|$gap|[,;!?]|\\.(?!\\d)|(?:sharp|to|for|with|and|or|'
    'on|in|from|about|near|by|the|my|then|at|until|till|regarding|$_parts)\\b))';

/// "Chapter 12", "room 5", "Rs. 50": a number that belongs to its word.
final _labelled = caseless('(?:\\b(?:room|gate|platform|flat|floor|chapter|'
    'class|grade|page|unit|lesson|question|part|section|block|sector|version|'
    'bus|train|flight|route|no|number|level|phase|table|seat|ward|line|exercise|'
    'problem|season|episode|ticket|order|invoice|semester|batch|item|day|week)'
    's?\\.?|\\b(?:table for|party of|group of|team of)|\\b(?:rs|inr|usd)\\.?|'
    '[₹\$€£#]) ?\\d+\\b(?:(?:,? and |, ?| to |-)\\d+\\b)*(?!:)');

int _number(String word) =>
    int.tryParse(word) ?? _numbers[word.toLowerCase()] ?? 0;
int _weekday(String name) =>
    'montuewedthufrisatsun'.indexOf(name.toLowerCase().substring(0, 3)) ~/ 3 +
    1;
int _month(String name) =>
    'janfebmaraprmayjunjulaugsepoctnovdec'
            .indexOf(name.toLowerCase().substring(0, 3)) ~/
        3 +
    1;

/// A time of day. Without "am", "pm" or anything like it, [isExact] is false
/// and [hour] is what a clock face shows, from 1 to 12. [isNextDay] is true
/// for the hours after midnight that belong to an evening.
typedef _Clock = ({int hour, int minute, bool isExact, bool isNextDay});

_Clock _exact(int hour, [int minute = 0]) =>
    (hour: hour, minute: minute, isExact: true, isNextDay: false);

/// Reads dates, times and repetitions out of an English sentence.
///
/// What was understood leaves [rest]. Nothing is thrown away silently: if a
/// number or a word about time is left over, or if a word can mean two times,
/// [isUnclear] says so and the user is asked.
class SpokenTime {
  SpokenTime(this.text, {required this.now}) : rest = _tidy(text);

  final String text;

  /// When the user spoke.
  final DateTime now;
  String rest;
  bool isAlarm = false;

  DateTime? time;
  DateTime? end;
  bool allDay = false;
  Recurrence? recurrence;

  /// A time of day was said, not only a day.
  bool hasClock = false;
  bool _isGuess = false;

  bool get isUnclear {
    if (_isGuess) return true;
    final left = rest.replaceAll(_labelled, 'x');
    return _unread.hasMatch(left) ||
        time != null && _loose.hasMatch(left) ||
        _appointment.hasMatch(left);
  }

  /// Spellings that dictation and hasty typing produce.
  static String _tidy(String text) => text
      .replaceAll(
          caseless(r'\b(?:tmrw?|tmw|tomm?orr?ow|tomm?or?ow|2morrow|2moro)\b'),
          'tomorrow')
      .replaceAll(caseless(r'\btonite\b'), 'tonight')
      .replaceAll(caseless(r"\bo'? ?clock\b"), "o'clock")
      .replaceAll(caseless(r'(?<=\d) ?ish\b'), '')
      .replaceAll(caseless(r"(?<=\b(?:\d|[ap]\.?m\.?|o'clock)) sharp\b"), '');

  /// Takes the first match of [pattern] out of the sentence that [read] can
  /// make sense of. Any other match stays where it is.
  T? read<T extends Object>(String pattern, T? Function(RegExpMatch m) read) {
    for (final match in caseless(pattern).allMatches(rest)) {
      final result = read(match);
      if (result == null) continue;
      rest = '${rest.substring(0, match.start)} $gap '
          '${rest.substring(match.end)}';
      return result;
    }
    return null;
  }

  bool take(String pattern) => read(pattern, (_) => true) ?? false;

  bool _says(String pattern) => caseless(pattern).hasMatch(text);

  /// Words about time that nothing could read.
  static final _unread = caseless('\\b(?:'
      '(?:every|each) (?:\\d+|other|second|third|few|alternate|hour|day|week|'
      'month|year|$_parts|$_anyDay)|'
      // "The weekly report" is a name, "a daily walk" is a habit.
      '(?<!\\b(?:the|this|my|our|your) )(?:daily|weekly|monthly|yearly|annually)|'
      '(?:once|twice|thrice|times) (?:a|an|every|per|in)|'
      'alternate days?|fortnight(?:ly)?|tomorrow|today|tonight|$_dayNames|'
      "\\d{1,2} ?(?:$_half|o'clock)|\\d{1,2}[:.]\\d{2}|half past|"
      'quarter (?:to|past)|noon|midnight|weekend|'
      '(?:next|this|coming) (?:week|month|year)|'
      '(?:end|start|beginning|middle) of|eod|eow|from now|'
      '\\d{1,2}(?:st|nd|rd|th)? (?:of )?(?:$_months)|(?:$_months) \\d{1,2}|'
      '(?:in|by|before|until|till|from|since|next) (?:$_months)|'
      '(?:in|after|within) $_count (?:minutes?|hours?|days?|weeks?|months?)|'
      '(?:on|by|before|due|until|till|from) (?:the )?\\d{1,2}'
      '(?:st|nd|rd|th|/\\d+)?|'
      '(?:at|after|around|within) $_hour(?! star)|'
      '(?:in|at|during|by|before|after|until|till) (?:the )?$_parts|'
      '(?:before|after|around) (?:lunch|dinner|breakfast|work|office|school|'
      'college|sunset|sunrise)|'
      "(?:on|by|before|after|until|till|this|next) (?:new year|christmas|diwali|"
      'holi|eid|easter)'
      ')\\b|\\d(?:st|nd|rd|th)$_end');

  /// Numbers and parts of the day that lead nowhere, next to a known time.
  static final _loose = caseless('\\b(?:$_hour|$_parts)$_end');

  /// "Call mom 7", said without "at".
  static final _appointment = caseless(
      r'^(?:remind me to )?(?:call|ring|phone|meet)\b.* (?:[1-9]|1[0-2])$');

  /// Reads the whole sentence. [part] and the rest depend on each other, so
  /// the order matters: "every Monday" before "Monday", "in 5 days" before
  /// "at 5".
  void readAll() {
    String? part;
    var rule = _repetition((p) => part = p);
    final moment = _moment();
    var day = moment == null ? _day() : null;
    part ??= _part();
    if (moment == null && day == null && _isToday) day = _inDays(0);
    if (rule != null && _isWeekly && day != null) {
      rule = Recurrence.weekly([day.weekday]);
    }
    final range = moment == null ? _range(part) : null;
    final clock =
        moment == null ? range?.$1 ?? _clock(part, day: day, rule: rule) : null;
    if (_isRepetitionAssumed && clock == null) _isGuess = true;

    recurrence = rule;
    hasClock = moment != null || clock != null;
    if (moment != null) {
      time = moment;
    } else if (clock != null) {
      time = _next(clock, day, repeats: rule != null);
    } else if (day != null || rule != null) {
      time = endOfDay(day ?? now);
      allDay = true;
    }
    if (time != null && rule != null) {
      final from = day ?? (allDay ? dayOf(now) : now);
      time = rule.firstFrom(from, time: time!);
      // "Every Friday night at 12" is on a Saturday.
      if (clock?.isNextDay ?? false) _isGuess = true;
    }
    if (time != null && !time!.isAfter(now)) _isGuess = true;
    if (range != null) end = _after(time!, range.$2);
  }

  // ── Repetition ────────────────────────────────────────────────────────────

  /// "Every week" without a day. A day may follow somewhere else.
  bool _isWeekly = false;

  /// "Monday to Friday" can also be one trip.
  bool _isRepetitionAssumed = false;

  Recurrence? _repetition(void Function(String part) onPart) {
    final part =
        read('\\b(?:every|each) $_parts\\b', (m) => m[1]!.toLowerCase());
    if (part != null) {
      onPart(part);
      return Recurrence.daily;
    }
    if (take('\\b(?:every ?day|each day|daily$_pause)\\b')) {
      return Recurrence.daily;
    }
    if (take(r'\b(?:(?:on |every )(?:weekdays?|working days?)|weekdays)\b')) {
      return Recurrence.weekly([1, 2, 3, 4, 5]);
    }
    if (take(r'\b(?:on (?:the )?weekends|every weekend)\b')) {
      return Recurrence.weekly([6, 7]);
    }
    final span = read(
        '\\b(every |each |on |from )?($_dayNames|$_shortDays)'
        '(?: ?- ?| to | through )($_dayNames|$_shortDays)\\b', (m) {
      final lead = m[1]?.trim().toLowerCase();
      if (lead == 'from') _isGuess = true;
      if (lead != 'every' && lead != 'each') _isRepetitionAssumed = true;
      final (first, last) = (_weekday(m[2]!), _weekday(m[3]!));
      return Recurrence.weekly([
        for (var i = 0; i <= (last - first) % 7; i++) (first - 1 + i) % 7 + 1,
      ]);
    });
    if (span != null) return span;

    const list = '$_anyDay(?:(?:,? and |, ?| )$_anyDay)*';
    Recurrence days(RegExpMatch m) => Recurrence.weekly([
          for (final name
              in caseless('\\b(?:$_dayNames|$_shortDays)').allMatches(m[0]!))
            _weekday(name[0]!),
        ]);
    final weekly = read('\\b(?:every|each) $list\\b', days) ??
        read(
            '\\b(?:on )?(?:$_dayNames)s(?:(?:,? and |, ?| )(?:$_dayNames)s)*\\b',
            days) ??
        read('\\bon $_anyDay(?:(?:,? and |, ?| )$_anyDay)+\\b', (m) {
          final rule = days(m);
          // Two days can be one exam in two parts.
          if (rule.weekdays.length < 3) _isGuess = true;
          return rule;
        });
    if (weekly != null) return weekly;

    return _monthly() ??
        read('\\b(?:every week|weekly$_pause)\\b(?! \\w+ing\\b)', (_) {
          _isWeekly = true;
          if (!caseless('\\b$_anyDay\\b').hasMatch(rest)) _isGuess = true;
          return Recurrence.weekly([now.weekday]);
        });
  }

  Recurrence? _monthly() {
    Recurrence? on(RegExpMatch m) {
      final day = int.parse(m[1]!);
      return day >= 1 && day <= 31 ? Recurrence.monthly(day) : null;
    }

    const month = '(?:every|each) month';
    const number = r'(\d{1,2})(?:st|nd|rd|th)?';
    return read('\\b(?:on )?(?:the )?last day of $month\\b',
            (_) => Recurrence.monthly(31)) ??
        read(
            '\\b(?:on )?(?:the )?$number (?:day )?(?:of |in )?$month\\b', on) ??
        read('\\b(?:$month|monthly) on (?:the )?$number\\b', on) ??
        read(
            '\\b(?:on )?(?:every|each) $_ordinal(?: of (?:the|every|each) month'
            '|$_pause)',
            on) ??
        read('\\b(?:$month|monthly$_pause)\\b', (_) {
          _isGuess = true;
          return Recurrence.monthly(now.day);
        });
  }

  // ── Days ──────────────────────────────────────────────────────────────────

  DateTime _inDays(int days) => DateTime(now.year, now.month, now.day + days);

  /// "In 20 minutes", "in an hour and a half", "2 hours from now".
  DateTime? _moment() {
    if (take(r'\b(?:in|after) half an hour\b|\bhalf an hour from now\b')) {
      return now.add(const Duration(minutes: 30));
    }
    const units = '(min(?:ute)?s?|hours?|hrs?)';
    DateTime plus(String count, String unit, [int minutes = 0]) => now.add(
        Duration(
            minutes:
                _number(count) * (unit.toLowerCase().startsWith('m') ? 1 : 60) +
                    minutes));
    return read(
            '\\b(?:in|after|within) $_count $units'
            '(?: and (a half)|(?: and)? $_count min(?:ute)?s?)?\\b', (m) {
          final isMinutes = m[2]!.toLowerCase().startsWith('m');
          if (isMinutes && (m[3] != null || m[4] != null)) return null;
          return plus(m[1]!, m[2]!, m[3] != null ? 30 : _number(m[4] ?? '0'));
        }) ??
        read('\\b$_count $units from now\\b', (m) => plus(m[1]!, m[2]!));
  }

  /// "Set a timer for 10 minutes".
  bool readTimer() {
    final span = read(
        '\\b(?:set|start)(?: me)?(?: an?| the)? timer (?:for|of) $_count '
        '(min(?:ute)?s?|hours?|hrs?)\\b',
        (m) => Duration(
            minutes: _number(m[1]!) *
                (m[2]!.toLowerCase().startsWith('m') ? 1 : 60)));
    if (span == null) return false;
    time = now.add(span);
    hasClock = true;
    return true;
  }

  DateTime? _day() {
    final later = read(
        '\\b(?:in|after|within) $_count (days?|weeks?|months?)\\b(?! \\w+ing\\b)'
        '|\\b$_count (days?|weeks?|months?) from now\\b', (m) {
      final n = _number(m[1] ?? m[3]!);
      return switch ((m[2] ?? m[4]!)[0].toLowerCase()) {
        'd' => _inDays(n),
        'w' => _inDays(7 * n),
        _ => _inMonths(n),
      };
    });
    if (later != null) return later;

    DateTime? on(String words, int days) =>
        read("\\b(?:$_before|for |due )?$words\\b(?!'s)", (_) => _inDays(days));
    return on('(?:the )?day after tomorrow', 2) ??
        on('tomorrow', 1) ??
        on('today', 0) ??
        read('\\b(?:the )?day after$_pause', (_) {
          _isGuess = true;
          return _inDays(2);
        }) ??
        _date() ??
        _weekdayAhead() ??
        read(r'\b(?:by )?next week\b', (_) {
          _isGuess = true;
          return _inDays(7);
        });
  }

  DateTime _inMonths(int months) {
    final last = DateTime(now.year, now.month + months + 1, 0);
    return now.day > last.day
        ? last
        : DateTime(now.year, now.month + months, now.day);
  }

  DateTime? _weekdayAhead() {
    DateTime ahead(String name, {bool isNext = false}) {
      final days = (_weekday(name) - now.weekday) % 7;
      // "Next Friday" on a Thursday, or "Thursday" on a Thursday, can mean
      // two days.
      if (days == 0 || isNext) _isGuess = true;
      return _inDays(days == 0 ? 7 : days);
    }

    return read(
            '\\b(on|next|this|coming|by|due|before|for|until|till) '
            "(?:(?:the )?($_dayNames)|($_shortDays))\\b(?!'s)",
            (m) =>
                ahead(m[2] ?? m[3]!, isNext: m[1]!.toLowerCase() == 'next')) ??
        // On its own only at an end of the sentence or next to a time, so
        // that "Black Friday sale" stays a title.
        read(
            "(?<!black |good )\\b($_dayNames)\\b(?!'s)"
            '(?=\\s*(?:\$|[,.$gap]|at\\b|by\\b|from\\b|\\d|$_parts\\b))'
            "|^($_dayNames)\\b(?!'s)",
            (m) => ahead(m[1] ?? m[3]!));
  }

  /// The next [day] of [month], or of any month.
  DateTime? _ahead(int day, int? month) {
    // Up to eight years, for the 29th of February.
    for (var i = 0; i <= 96; i++) {
      final date = DateTime(now.year, now.month + i, day);
      if (date.day != day || month != null && date.month != month) continue;
      if (!date.isBefore(dayOf(now))) return date;
    }
    return null;
  }

  DateTime? _date() {
    DateTime? next(int day, int month, String? year) {
      if (year == null) return _ahead(day, month);
      final date = DateTime(2000 + int.parse(year) % 1000, month, day);
      return date.month == month && date.day == day ? date : null;
    }

    const lead = '(?:$_before|on |due )?(?:the )?';
    const year = r'(?:,? (20\d{2}))?';
    const number = r'(\d{1,2})(?:st|nd|rd|th)?';
    return read(
            '\\b(?:from |between )?$number ?(?:-|–|to|till|until|and) ?'
            '\\d{1,2}(?:st|nd|rd|th)?(?: of)? ($_months)$year\\b', (m) {
          _isGuess = true; // AURA keeps one day, not a span of days.
          return next(int.parse(m[1]!), _month(m[2]!), m[3]);
        }) ??
        read('\\b$lead$number(?: of)? ($_months)$year\\b',
            (m) => next(int.parse(m[1]!), _month(m[2]!), m[3])) ??
        read(
            '\\b$lead($_months) (\\d{1,2})(?:st|nd|rd|th)?$year\\b'
            '(?! ?(?:[ap]\\.?m|:))',
            (m) => next(int.parse(m[2]!), _month(m[1]!), m[3])) ??
        read(
            '\\b(?:on |by |before |due )?'
            '(\\d{1,2})[/.-](\\d{1,2})[/.-]((?:20)?\\d{2})\\b',
            (m) => _numeric(m[1]!, m[2]!, m[3], next)) ??
        read(
            '\\b(?:on|by|before|due|until|till) (\\d{1,2})/(\\d{1,2})\\b$_pause',
            (m) => _numeric(m[1]!, m[2]!, null, next)) ??
        read(
            '\\b(?:on|by|before|due|due on|until|till) (?:the )?$_ordinal'
            '$_pause',
            (m) => _ahead(int.parse(m[1]!), null));
  }

  /// 5/4 is the 5th of April in India and the 4th of May in America.
  DateTime? _numeric(String first, String second, String? year,
      DateTime? Function(int day, int month, String? year) next) {
    final (a, b) = (int.parse(first), int.parse(second));
    if (a <= 12 && b <= 12 && a != b) _isGuess = true;
    return b <= 12
        ? next(a, b, year)
        : a <= 12
            ? next(b, a, year)
            : null;
  }

  // ── Times ─────────────────────────────────────────────────────────────────

  bool _isToday = false;

  /// "In the evening", "tomorrow morning", "7 evening". Not the evening in
  /// "evening party".
  String? _part() {
    if (take("\\b(?:for |by )?tonight\\b(?!'s)")) {
      _isToday = true;
      return 'night';
    }
    String name(String words, String part) {
      _isVague = caseless('\\b(?:early|late)\\b').hasMatch(words);
      return part.toLowerCase();
    }

    return read('\\b(in(?: the)?|this|at) $_parts\\b(?! \\w+ing\\b)', (m) {
          if (m[1]!.toLowerCase() == 'this') _isToday = true;
          return name(m[0]!, m[2]!);
        }) ??
        read('(?<=$gap\\s{0,3})$_parts\\b', (m) => name(m[0]!, m[1]!)) ??
        read('(?<=\\d ?)$_parts\\b', (m) => name(m[0]!, m[1]!)) ??
        read("\\b$_parts(?=(?: at)? \\d{1,2}\\b(?! ?$_units)$_pause)",
            (m) => name(m[0]!, m[1]!)) ??
        read("\\b$_parts(?=\\s*$gap)", (m) => name(m[0]!, m[1]!));
  }

  /// "Early morning" is no time to be reminded at without asking.
  bool _isVague = false;

  /// Works out what [hour] means together with "am", "pm" or a part of the day.
  _Clock? _face(int hour, int minute, String? half, String? part) {
    if (hour > 23 || minute > 59) return null;
    if (half != null) {
      if (hour < 1 || hour > 12) return null;
      return _exact(hour % 12 + (half.toLowerCase() == 'p' ? 12 : 0), minute);
    }
    if (hour > 12 || hour == 0) return _exact(hour, minute);
    if (part == null) {
      return (hour: hour, minute: minute, isExact: false, isNextDay: false);
    }
    // Twelve to four at night is after midnight.
    final isLate = part == 'night' && (hour == 12 || hour <= 4);
    final fits = switch (part) {
      'morning' => hour >= 3 && hour < 12,
      'afternoon' => hour == 12 || hour <= 6,
      'evening' => hour >= 4 && hour <= 10,
      _ => isLate || hour >= 6,
    };
    if (!fits) _isGuess = true;
    return (
      hour: hour % 12 + (part == 'morning' || isLate ? 0 : 12),
      minute: minute,
      isExact: true,
      isNextDay: isLate,
    );
  }

  bool _isNamed(RegExpMatch m) =>
      caseless(r'\b(?:the|a|an|my|our)$')
          .hasMatch(rest.substring(0, m.start).trimRight()) &&
      caseless(r'^ \w').hasMatch(rest.substring(m.end));

  _Clock? _clock(String? part, {DateTime? day, Recurrence? rule}) {
    _Clock? face(String hour, [String? minute, String? half]) =>
        _face(_number(hour), _number(minute ?? '0'), half, part);

    final named =
        read('\\b$_before?(?:12 )?(?:noon|midday)\\b', (_) => _exact(12)) ??
            read('\\b$_before?(?:12 )?midnight\\b',
                (_) => (hour: 0, minute: 0, isExact: true, isNextDay: true)) ??
            read(
                '\\b$_before?(half|quarter|$_count(?: minutes)?) past $_hour'
                '(?: ?$_half|\\b)', (m) {
              final minute = switch (m[1]!.toLowerCase()) {
                'half' => 30,
                'quarter' => 15,
                _ => _number(m[2]!),
              };
              return face(m[3]!, '$minute', m[4]);
            }) ??
            read('\\b(?:at |by )?quarter to $_hour(?: ?$_half|\\b)', (m) {
              final next = face(m[1]!, null, m[2]);
              if (next == null) return null;
              final hours = next.isExact ? 24 : 12;
              final hour = (next.hour + hours - 1) % hours;
              return (
                hour: hour == 0 && !next.isExact ? 12 : hour,
                minute: 45,
                isExact: next.isExact,
                isNextDay: next.isNextDay,
              );
            });
    if (named != null) return named;

    // With am or pm, or with minutes, a number is surely a time.
    final sure = read(
            '(?<![\\d:./])\\b$_before?(?:for )?$_hour(?:[:. ]?([0-5]\\d)|'
            ' ($_minuteWords))? ?$_half', (m) {
          // "The 7 pm show" says when the show is.
          if (_isNamed(m)) _isGuess = true;
          return face(m[1]!, m[2] ?? m[3], m[4]);
        }) ??
        read('(?<![\\d:./])\\b$_before?(?:for )?(\\d{1,2}):(\\d{2})\\b(?!:)',
            (m) => face(m[1]!, m[2])) ??
        read("\\b$_before?$_hour o'clock\\b", (m) => face(m[1]!));
    if (sure != null) return sure;

    // "At 5", "by five", "before 6 30", "at 530". An alarm can also be "for 7"
    // or "to 7".
    const minutes = '(?:[. ]?([0-5]\\d)| ($_minuteWords))?\\b(?! ?$_units)';
    final lead = isAlarm
        ? '(?:$_before|for |to )'
        : '(?:at |by |before |after |around |from |until |till )';
    final led =
        read('(?<![\\d:./])(?<!\\bone )\\b$lead(?!20[2-9]\\d\\b)$_hour$minutes',
            (m) {
      final before = rest.substring(0, m.start).trimRight();
      final isClear = before.isEmpty ||
          before.endsWith(gap) ||
          caseless('^$_pause').hasMatch(rest.substring(m.end));
      if (!isClear) {
        // "Look at 5 houses" is no time, "at 5 buy milk" may be one.
        if (caseless(r'^ \w+s\b').hasMatch(rest.substring(m.end))) return null;
        _isGuess = true;
      }
      return face(m[1]!, m[2] ?? m[3]);
    });
    if (led != null) return led;

    // "Tomorrow morning 7", "alarm 7", and perhaps "tomorrow 5".
    if (isAlarm || part != null || day != null || rule != null) {
      final bare = read('(?<=(?:^|$gap)\\s*)$_hour$minutes$_pause', (m) {
        final clock = face(m[1]!, m[2] ?? m[3]);
        if (clock != null && !isAlarm && part == null) _isGuess = true;
        return clock;
      });
      if (bare != null) return bare;
    }

    // A part of the day is no time for an alarm.
    if (isAlarm || part == null) return null;
    if (_isVague) _isGuess = true;
    return _exact(switch (part) {
      'morning' => 9,
      'afternoon' => 15,
      'evening' => 18,
      _ => 20,
    });
  }

  /// "From 3 to 4 pm", "10:30 - 11:30". Needs a word or a sign that it is
  /// about time: "3 to 4 apples" is not.
  (_Clock, _Clock)? _range(String? part) {
    const time = r'(\d{1,2})(?:[:.](\d{2}))?(?: ?([ap])\.? ?m\b\.?)?';
    return read(
        '(?<![\\d:./-])(?:\\b(from |between ))?$time '
        '?(-|–|to|till|until|and) ?$time(?![\\d/:-])(?! ?$_units)', (m) {
      final lead = m[1]?.trim().toLowerCase();
      // "At 8 am and 8 pm" are two times.
      if (m[5]!.toLowerCase() == 'and' && lead != 'between') return null;
      final hasSign = m[4] != null || m[8] != null;
      final hasMinutes = m[3] != null && m[7] != null;
      if (!hasSign && !hasMinutes) {
        final isNextToDay =
            rest.substring(0, m.start).trimRight().endsWith(gap) &&
                caseless('^$_pause').hasMatch(rest.substring(m.end));
        if (lead == null && !isNextToDay) return null;
        if (lead == null || part == null) _isGuess = true;
      }
      final endHour = int.parse(m[6]!);
      final startHour = int.parse(m[2]!);
      final startMinute = _number(m[3] ?? '0');
      final endMinute = _number(m[7] ?? '0');

      int minutes(_Clock c) => c.hour * 60 + c.minute;
      if (m[4] == null && m[8] != null && startHour <= 12) {
        final end = _face(endHour, endMinute, m[8], null);
        if (end == null) return null;
        // The later of the two that is still before the end.
        final morning = _exact(startHour % 12, startMinute);
        final evening = _exact(startHour % 12 + 12, startMinute);
        return (minutes(evening) < minutes(end) ? evening : morning, end);
      }
      var start = _face(startHour, startMinute, m[4], part);
      if (start == null) return null;
      if (!start.isExact) {
        if (_isOpen(start.hour)) _isGuess = true;
        start = _usual(start);
      }
      var end = _face(endHour, endMinute, m[8], null);
      if (end == null) return null;
      if (m[8] == null && endHour <= 12) {
        final morning = _exact(endHour % 12, endMinute);
        end = minutes(morning) > minutes(start)
            ? morning
            : _exact(endHour % 12 + 12, endMinute);
      }
      return (start, end);
    });
  }

  /// "Remind me 30 minutes before", in minutes.
  int? readLead() => read(
      '(?:,? ?(?:and )?)\\bremind me $_count (minutes?|mins?|hours?|days?) '
      '(?:before|earlier|in advance)\\b(?: it| that| the)?',
      (m) =>
          _number(m[1]!) *
          switch (m[2]![0].toLowerCase()) { 'd' => 1440, 'h' => 60, _ => 1 });

  /// How long something takes: "for 2 hours".
  Duration? readLength() => read(
      '\\bfor $_count (min(?:ute)?s?|hours?|hrs?)\\b',
      (m) => Duration(
          minutes:
              _number(m[1]!) * (m[2]!.toLowerCase().startsWith('m') ? 1 : 60)));

  // ── Morning or evening ────────────────────────────────────────────────────

  late final bool _isEvening =
      _says(r'\b(?:dinner|supper|party|movie|film|concert|drinks|reception)\b');
  late final bool _isMorning =
      !_isEvening && _says(r'\b(?:breakfast|jogging|sunrise|morning)\b');

  late final bool _isWork = _says(
      r'\b(?:class|exam|lecture|school|college|office|interview|meeting)\b');

  /// People do things at 7 in the morning and at 7 in the evening.
  bool _isOpen(int hour) =>
      !_isEvening && !_isMorning && hour >= 6 && hour <= 8;

  _Clock _usual(_Clock clock) {
    final hour = clock.hour;
    final earliest = isAlarm
        ? 1
        : _isMorning
            ? 4
            : _isWork
                ? 7
                : 9;
    final isMorning =
        hour >= earliest && hour <= 11 && (isAlarm || !_isEvening);
    return _exact(hour % 12 + (isMorning ? 0 : 12), clock.minute);
  }

  /// When [clock] comes on [day], or next if no day was named.
  DateTime _next(_Clock clock, DateTime? day, {required bool repeats}) {
    DateTime on(DateTime day, int hour, [int days = 0]) =>
        DateTime(day.year, day.month, day.day + days, hour, clock.minute);
    if (clock.isExact) {
      if (day != null) return on(day, clock.hour, clock.isNextDay ? 1 : 0);
      final today = on(now, clock.hour);
      return today.isAfter(now) ? today : on(now, clock.hour, 1);
    }

    final usual = _usual(clock).hour;
    final (am, pm) = (clock.hour % 12, clock.hour % 12 + 12);
    if (repeats || day != null && day != dayOf(now)) {
      // An alarm at 2 can be for the night or for a nap.
      if (isAlarm ? clock.hour <= 3 || clock.hour == 12 : _isOpen(clock.hour)) {
        _isGuess = true;
      }
      return on(day ?? now, usual);
    }

    final ahead = [
      for (final days in [0, if (day == null) 1])
        for (final hour in [am, pm])
          if (on(now, hour, days) case final t
              when t.isAfter(now) && _isLikely(clock.hour, t))
            t,
    ];
    if (ahead.isEmpty) return on(now, usual);
    final first = ahead.first;
    if (isAlarm) {
      // In the afternoon, "wake me at 5" may be the end of a nap.
      final other = on(now, pm);
      if (first.hour == am &&
          other.isAfter(now) &&
          other.isBefore(first) &&
          other.difference(now) < const Duration(hours: 6)) {
        _isGuess = true;
      }
    } else if (first.hour >= 22 && !_isEvening ||
        _isOpen(clock.hour) && dayOf(first) != dayOf(now)) {
      _isGuess = true;
    }
    return first;
  }

  bool _isLikely(int face, DateTime time) {
    final isMorning = time.hour < 12;
    if (isAlarm) return isMorning || face <= 3 || face == 12;
    if (_isEvening) return !isMorning;
    if (_isMorning) return isMorning;
    return !isMorning || face >= 6 && face <= 11;
  }

  static DateTime _after(DateTime start, _Clock clock) {
    final end =
        DateTime(start.year, start.month, start.day, clock.hour, clock.minute);
    return end.isAfter(start)
        ? end
        : DateTime(
            start.year, start.month, start.day + 1, clock.hour, clock.minute);
  }
}
