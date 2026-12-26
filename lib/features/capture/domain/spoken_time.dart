import '../../items/domain/item_service.dart';
import '../../items/domain/item_time.dart';
import '../../items/domain/recurrence.dart';

final _compiled = <String, RegExp>{};

/// Compiling these patterns takes much longer than using them, so each is
/// kept. Only for patterns that do not depend on what the user said.
RegExp caseless(String pattern) =>
    _compiled[pattern] ??= RegExp(pattern, caseSensitive: false);

const _dayNames = 'monday|tuesday|wednesday|thursday|friday|saturday|sunday';
const _shortDays = 'mon|tues?|weds?|thu(?:rs?)?|fri|sat|sun';
const _anyDay = '(?:$_dayNames|$_shortDays)';
const _parts = '(?:early |late )?(morning|afternoon|evening|night)';
const _months = 'jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|'
    'july?|aug(?:ust)?|sep(?:t(?:ember)?)?|oct(?:ober)?|nov(?:ember)?|'
    'dec(?:ember)?';
const _ones = {
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'six': 6,
  'seven': 7,
  'eight': 8,
  'nine': 9,
};
const _numbers = {
  'a': 1,
  'an': 1,
  ..._ones,
  'ten': 10,
  'eleven': 11,
  'twelve': 12,
  'thirteen': 13,
  'fourteen': 14,
  'fifteen': 15,
  'sixteen': 16,
  'seventeen': 17,
  'eighteen': 18,
  'nineteen': 19,
  'twenty': 20,
  'thirty': 30,
  'forty': 40,
  'fifty': 50,
  'sixty': 60,
  'ninety': 90,
};
const _ordinals = [
  'first', 'second', 'third', 'fourth', 'fifth', 'sixth', 'seventh', //
  'eighth', 'ninth', 'tenth', 'eleventh', 'twelfth', 'thirteenth',
  'fourteenth', 'fifteenth', 'sixteenth', 'seventeenth', 'eighteenth',
  'nineteenth', 'twentieth', 'twenty first', 'twenty second', 'twenty third',
  'twenty fourth', 'twenty fifth', 'twenty sixth', 'twenty seventh',
  'twenty eighth', 'twenty ninth', 'thirtieth', 'thirty first',
];

/// "Twenty first" before "first", so that the longer one is found.
final _ordinalWords =
    _ordinals.reversed.map((o) => o.replaceFirst(' ', '[ -]')).join('|');
final _countWords = '(?:\\d{1,3}|(?:twenty|thirty|forty|fifty)[ -]'
    '(?:${_ones.keys.join('|')})|${_numbers.keys.toList().reversed.join('|')})';
final _count = '($_countWords)';
const _minuteUnits = '(?:min(?:ute)?s?)';
const _hourUnits = '(?:hours?|hrs?)';

/// "Half an hour", "1.5 hours", "two and a half hours", "1 hour 20 minutes".
final _span = '(?:half an hour|(?:\\d{1,2}\\.\\d|$_countWords)(?: and a half)? '
    '(?:$_minuteUnits|$_hourUnits)\\b'
    '(?: and a half\\b|(?: and)? $_countWords $_minuteUnits\\b)?)';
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
    'page|unit|lesson|question|part|section|block|sector|version|'
    'bus|train|flight|route|no|number|level|phase|table|seat|ward|line|exercise|'
    'problem|season|episode|ticket|order|invoice|semester|batch|item|day|week)'
    's?\\.?|\\b(?:table for|party of|group of|team of)|\\b(?:rs|inr|usd)\\.?|'
    '[₹\$€£#]) ?\\d+\\b(?:(?:,? and |, ?| to |-)\\d+\\b)*(?!:)|'
    // "Class 9 to 11" is more likely a time.
    '\\b(?:class|grade) \\d+\\b(?!:)');

int _number(String word) =>
    int.tryParse(word) ??
    word
        .toLowerCase()
        .split(RegExp('[ -]'))
        .fold(0, (sum, part) => sum + (_numbers[part] ?? 0));

/// "5", "5th" or "fifth".
int _dayOfMonth(String word) {
  final digits = RegExp(r'^\d+').stringMatch(word);
  return digits != null
      ? int.parse(digits)
      : _ordinals.indexOf(word.toLowerCase().replaceAll('-', ' ')) + 1;
}

/// How long a [_span] is. Null for "10 minutes and a half".
Duration? _length(String span) {
  if (span.toLowerCase().startsWith('half')) {
    return const Duration(minutes: 30);
  }
  final m = caseless('^(\\d+\\.\\d|$_countWords)( and a half)? (m|h)[a-z]*'
          '(?:( and a half)|(?: and)? $_count m)?')
      .firstMatch(span)!;
  final hasHalf = m[2] != null || m[4] != null;
  final isMinutes = m[3]!.toLowerCase() == 'm';
  if (isMinutes && (hasHalf || m[5] != null)) return null;
  final count = double.tryParse(m[1]!) ?? _number(m[1]!);
  return Duration(
      minutes: ((count + (hasHalf ? 0.5 : 0)) * (isMinutes ? 1 : 60)).round() +
          _number(m[5] ?? '0'));
}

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

  /// Whether the user has to look at it.
  ///
  /// The reader does not know what it did not understand. So it is sure only
  /// if nothing is left that could be about time.
  bool get isUnclear {
    if (_isGuess) return true;
    var left = rest.replaceAll(_labelled, 'x');
    if (recurrence == null) {
      // "Read for 20 minutes" says how long, not when.
      left = left.replaceAll(
          hasClock ? _howLong : caseless('${_howLong.pattern}|$_howManyDays'),
          'x');
    } else {
      // "The weekly review every Sunday" says the same twice.
      final word = recurrence!.dayOfMonth != null
          ? 'monthly'
          : recurrence == Recurrence.daily
              ? 'daily'
              : 'weekly';
      left =
          left.replaceAll(caseless('\\b(?:$word|repeating|recurring)\\b'), 'x');
    }
    return _unread.hasMatch(left) ||
        time != null && _loose.hasMatch(left) ||
        _appointment.hasMatch(left);
  }

  static final _howLong =
      caseless('\\bfor (?:about |around |at least )?$_span\\b');
  static final _howManyDays =
      '\\bfor (?:about |around |at least )?$_countWords '
      '(?:days?|nights?|weeks?|months?|years?)\\b';

  /// Spellings that dictation and hasty typing produce.
  static String _tidy(String text) => text
      // "In 2h", "in 1h 30m", "in 45m". Without "in", "45m" can be metres.
      .replaceAllMapped(
          caseless(r'(?<=\bin )(?:(\d{1,2}) ?h ?)?(\d{1,3}) ?m\b'),
          (m) => '${m[1] == null ? '' : '${m[1]} hours '}${m[2]} minutes')
      // "In 1h30" is a span, "at 18h30" a time.
      .replaceAllMapped(
          caseless(r'(?<=\b(?:in|for) )(\d{1,2}) ?h ?([0-5]\d)\b(?! ?m)'),
          (m) => '${m[1]} hours ${m[2]} minutes')
      .replaceAllMapped(
          caseless(r'\b(\d{1,2})h([0-5]\d)\b'), (m) => '${m[1]}:${m[2]}')
      .replaceAllMapped(
          caseless(r'\b(\d{1,2}(?:\.\d)?) ?h\b'), (m) => '${m[1]} hours')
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

  /// Words that are about time wherever they stand.
  static final _unread = () {
    const unit = '(?:minutes?|mins?|hours?|hrs?|days?|nights?|weeks?|months?|'
        'years?|fortnights?)';
    const holiday = "(?:christmas|x-?mas|new year'?s?|diwali|holi|eid|easter|"
        "thanksgiving|halloween|valentine'?s?|navratri|rakhi|pongal|onam|"
        '(?:republic|independence|boxing|labou?r) day|dussehra|dasara|'
        'durga puja|ganesh chaturthi|raksha bandhan|janmashtami|karva chauth|'
        'sankranti|lohri|baisakhi|ugadi|ramadan|ramzan|muharram)';
    return caseless([
      // Repetition. "The weekly report" is a name, "a daily walk" a habit.
      '\\b(?:every|each) (?:\\d+|other|few|alternate|$_countWords|'
          '$_ordinalWords|(?:\\w+ )?$unit|$_parts|$_anyDay|$_months)\\b',
      '(?<!\\b(?:the|this|my|our|your) )'
          '\\b(?:daily|(?:bi-?)?weekly|(?:bi-?)?monthly|yearly|annually|'
          'hourly|nightly|quarterly|repeating|recurring)\\b',
      '\\b(?:once|twice|thrice|times) (?:a|an|every|per|in)\\b',
      '\\b(?:alternate days?|fortnight(?:ly)?|except (?:for |on )?$_anyDay)\\b',
      // Days
      '\\b(?:yesterday|today|tomorrow|tonight|weekends?|$_dayNames)\\b',
      '(?<!\\b(?:the|an?|my|he|she|it|we|they|i) )\\b(?:$_shortDays)$_end',
      '\\b(?:last|past|previous|next|this|coming|mid|early|late)[ -]'
          '(?:$unit|$_parts|$_months)\\b',
      '\\b(?:end|start|beginning|middle) of\\b|\\b(?:eod|eow|eom)\\b',
      '\\b(?:week|month|year)[ -]end\\b|\\b(?:working|business) days?\\b',
      '\\bsame time\\b|\\bthis time (?:on|next|last)\\b',
      '\\b\\d{1,2}(?:st|nd|rd|th)? (?:of )?(?:$_months)\\b',
      '\\b(?:$_months) (?:\\d{1,2}|$_ordinalWords)\\b',
      '\\b(?:in|by|before|until|till|from|since|of) (?:$_months)\\b',
      '\\b(?:on|by|before|due|until|till|from) (?:the )?'
          '(?:\\d{1,2}(?:st|nd|rd|th|/\\d+)?|(?:$_ordinalWords)$_end)\\b',
      '\\d(?:st|nd|rd|th)$_end',
      '\\b\\d{4}-\\d{1,2}-\\d{1,2}\\b',
      '\\b$holiday(?: (?:eve|day|$_parts))?$_end',
      '\\b(?:on|by|before|after|until|till) $holiday\\b',
      // Spans
      '(?:\\d|\\b(?:$_countWords|half|couple of|few|several|many))[ -]?$unit\\b',
      '\\b$unit (?:before|after|from|ago|later|earlier|in advance)\\b',
      '\\b(?:set|start)\\b.{0,30}\\btimer\\b|\\btimer (?:for|of)\\b',
      '\\b(?:until|till|from now|onwards)\\b',
      '\\bin (?:\\d{1,3}|five|ten|fifteen|twenty|thirty|forty|fifty)$_end',
      // Times
      "\\b\\d{1,2} ?(?:$_half|o'clock)|\\b\\d{1,2}[:.]\\d{2}\\b",
      '\\b(?:half|quarter|$_countWords) (?:past|to) $_hour\\b(?! ?$_units)$_end',
      '\\b(?:noon|midday|midnight)\\b|\\bhalf $_hour\\b',
      '\\b\\d{1,2} ?(?:-|–|to|or) ?\\d{1,2}'
          '(?:$_end| (?:with|at|in|on|for)\\b)',
      '\\b(?:at|after|around|within) $_hour\\b(?! star)',
      '\\b(?:in|at|during|by|before|after) (?:the )?$_parts\\b',
      '\\b(?:before|after|around) (?:lunch|dinner|breakfast|work|office|school|'
          'college|sunset|sunrise)\\b',
      // A word that led to something and now leads nowhere.
      '\\b(?:not|last|except|than|or|between|since|mid|early|late|every|each)'
          '\\s*$gap',
    ].join('|'));
  }();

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
    if (rule != null) rule = _withoutExceptions(rule);
    if (rule != null) _readLimit();
    // "Twice daily": AURA reminds once a day.
    if (_says('\\b(?:twice|thrice|times|\\d ?x) '
        '(?:daily|weekly|monthly|every|each)\\b|'
        '\\b(?:daily|every ?day|each day) '
        '(?:twice|thrice|\\d ?x|$_countWords times)\\b')) {
      _isGuess = true;
    }
    final moment = _moment();
    var day = moment == null ? _day() : null;
    part ??= _part();
    if (moment == null && _isToday) {
      day ??= _inDays(0);
      // "Watch Friday the 13th tonight"
      if (day != _inDays(0)) _isGuess = true;
    }
    if (rule != null && _isWeekly && day != null) {
      rule = Recurrence.weekly([day.weekday]);
    }
    final range = moment == null ? _range(part) : null;
    var clock =
        moment == null ? range?.$1 ?? _clock(part, day: day, rule: rule) : null;
    if (clock != null && part == null) clock = _asNamed(clock);
    if (_isRepetitionAssumed && clock == null) _isGuess = true;
    // "Until 5" says when something ends, not when it is.
    if (range == null && _says(r'\b(?:until|till|til)\b')) _isGuess = true;
    // Does midnight on Friday begin the day or end it?
    if (clock != null && clock.isNextDay && part == null && day != null) {
      _isGuess = true;
    }
    // "On the 1st and the 15th of every month"
    if (rule != null && day != null && !_isWeekly && !rule.includes(day)) {
      _isGuess = true;
    }
    // "Every day before the 5th" ends there.
    if (rule != null && day != null && _says('\\b(?:by|before) ')) {
      _isGuess = true;
    }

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
    final part = read(
        '\\b(?:every|each) (?:single )?$_parts\\b', (m) => m[1]!.toLowerCase());
    if (part != null) {
      onPart(part);
      return Recurrence.daily;
    }
    if (take('\\b(?:every ?(?:single )?day|each day|daily$_pause)\\b')) {
      return Recurrence.daily;
    }
    // "A weekday alarm"
    final isKind = isAlarm ? '(?=\\s*$gap)' : '(?!)';
    if (take('\\b(?:(?:on |every )(?:weekdays?|working days?)|weekdays|'
        'weekday$isKind)\\b')) {
      return Recurrence.weekly([1, 2, 3, 4, 5]);
    }
    if (take('\\b(?:on (?:the )?weekends|every weekend|weekend$isKind)\\b')) {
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
        read('\\b(on )?(?:$_dayNames)s(?:(?:,? and |, ?| )(?:$_dayNames)s)*\\b',
            (m) {
          // "Read Tuesdays with Morrie"
          if (m[1] == null &&
              !caseless(
                      '^\\s*(?:\$|[,.\\d]|(?:at|from|in|by|before|after|and)\\b)')
                  .hasMatch(rest.substring(m.end))) {
            _isGuess = true;
          }
          return days(m);
        }) ??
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
        }) ??
        _dailyHabit();
  }

  /// "Daily walk at 6". The daily report may be due only once.
  Recurrence? _dailyHabit() {
    if (!_says(r'^(?:my )?daily\b')) return null;
    _isGuess = true;
    return Recurrence.daily;
  }

  /// "Every day except Sunday".
  Recurrence? _withoutExceptions(Recurrence rule) {
    const name = '(?:(?:$_dayNames|$_shortDays)s?|weekends?|weekdays?)';
    final left = read(
        '(?:,? ?)\\b(?:except|excluding|but(?: not)?|not on|apart from|other than|'
        'besides|save|without)'
        '(?: for| on)?(?: the)? $name(?:(?:,? (?:and|or) |, ?| )$name)*\\b',
        (m) {
      final out = {
        for (final day
            in caseless('\\b(?:$name)\\b').allMatches(m[0]!).map((d) => d[0]!))
          ...switch (day.toLowerCase()) {
            'weekend' || 'weekends' => const [6, 7],
            'weekday' || 'weekdays' => const [1, 2, 3, 4, 5],
            _ => [_weekday(day)],
          },
      };
      final days = rule == Recurrence.daily
          ? const [1, 2, 3, 4, 5, 6, 7]
          : rule.weekdays.toList();
      return days.where((d) => !out.contains(d)).toList();
    });
    if (left == null) return rule;
    if (left.isNotEmpty) return Recurrence.weekly(left);
    _isGuess = true;
    return rule;
  }

  /// "Until 5 January", "for 5 days". AURA repeats without an end, so the
  /// words stay in the title and the user decides.
  void _readLimit() {
    const day = '(?:the )?(?:(?:next|this|end of) (?:the )?)*(?:'
        '\\d{1,2}(?:st|nd|rd|th)?(?: of)? (?:$_months)(?:,? 20\\d{2})?|'
        '\\d{1,2}(?:st|nd|rd|th)|'
        '(?:$_months)(?: \\d{1,2}(?:st|nd|rd|th)?)?(?:,? 20\\d{2})?|'
        '$_anyDay|tomorrow|week|month|year)';
    _limit = read(
        '\\b(?:until|till|til|up ?to|through) $day\\b|'
        '\\bfor (?:the )?(?:next )?$_countWords (?:days?|weeks?|months?|years?)\\b',
        (m) => m[0]!);
    if (_limit != null) _isGuess = true;
  }

  String? _limit;

  /// What was not understood: the title.
  String get leftover => _limit == null ? rest : '$rest $_limit';

  Recurrence? _monthly() {
    Recurrence? on(RegExpMatch m) {
      final day = _dayOfMonth(m[1]!);
      return day >= 1 && day <= 31 ? Recurrence.monthly(day) : null;
    }

    const month = '(?:every|each) month';
    final number = '(\\d{1,2}(?:st|nd|rd|th)?|$_ordinalWords)';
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
    DateTime? after(RegExpMatch m) {
      final span = _length(m[1]!);
      return span == null ? null : now.add(span);
    }

    return read(
            '\\b(?:in|after|within) (?:about |around |roughly |exactly |just )?'
            "($_span)\\b(?:(?:'s?)? time\\b| or so\\b)?",
            after) ??
        read('\\b($_span) from now\\b', after);
  }

  /// "Set a timer for 10 minutes", "10 minute timer".
  bool readTimer() {
    const start = '(?:(?:set|start|put)(?: me)?(?: an?| the)? )?';
    final span = read('\\b${start}timer (?:for |of )?($_span)\\b',
            (m) => _length(m[1]!)) ??
        read('\\b$start($_span) (?:timer|alarm)\\b', (m) => _length(m[1]!)) ??
        // "A 10-minute timer"
        read('\\b$start($_countWords)[ -](min(?:ute)?|hour) (?:timer|alarm)\\b',
            (m) => _length('${m[1]} ${m[2]}'));
    if (span == null) return false;
    time = now.add(span);
    hasClock = true;
    return true;
  }

  /// "Set two alarms": AURA sets one at a time.
  bool isSeveral = false;

  /// "Wake me up", "set a gym alarm", "6 am alarm". What stands between the
  /// verb and "alarm" stays in the sentence.
  bool readAlarm() {
    const set =
        r'\b(?:i )?(?:set(?: ?up| me up)?|add|create|make|put|keep|need|'
        r'want|schedule|give|start|ring)(?: me)?';
    const which = '(?: an?| the| my| another| one(?: more)?)?'
        '(?: new| early| quick| separate| second| one-time)?';
    const time = '(?:\\d[\\w:.]*|[ap]\\.?m\\.?|early|tomorrow|daily|'
        'every ?day|weekday|weekend|morning|afternoon|evening|night|$_anyDay)';
    // "The fire alarm", "alarm system", "set the table before the alarm rings"
    const end =
        '\\balarm\\b(?=\\s*(?:\$|[,.!;:]|\\d|(?:for|at|to|on|in|by|every|each|'
        'today|tomorrow|tonight|called|named|titled|labell?ed|with|after|'
        'before|around|from|and|so|because|please|daily|weekdays|'
        '$_anyDay|$_parts)\\b))';
    if (_isDevice) return false;
    isSeveral = take('$set(?: my| \\d| two| three| four| five| some| a few)?'
        r'(?: new)? alarms\b');
    return isAlarm = isSeveral ||
        take('$set$which alarm(?: clock)?\\b(?! system)|'
            r'\bwake me(?: up)?\b|\bget me up\b|'
            r'\b(?:wake|get) up\b(?= (?:at|by|early|before|around|on|every|'
            r'tomorrow)\b)|'
            r'^(?:an? |my |the |new )?(?:wake[- ]?up )?alarm\b(?! (?:clock|system))') ||
        _takeAround('$set(?: an?| the| my| another)?'
            "((?: (?!to\\b|alarm)[\\w:.'-]+){1,3}) $end") ||
        _takeAround('^(?:an? |my |the )?((?:$time ){1,4})$end');
  }

  /// A thing that makes a noise, not something AURA can set.
  late final bool _isDevice = _says('\\b(?:fire|smoke|gas|car|bike|house|home|'
      'door|burglar|security)[ -]alarms?\\b');

  /// "Gym alarm at 6": perhaps an alarm, perhaps something to do.
  bool get mayBeAlarm =>
      !isAlarm && !_isDevice && _says(r'\balarm\b(?! (?:clock|system))');

  /// Takes out the first match of [pattern], except for what its group holds.
  bool _takeAround(String pattern) {
    final match = caseless(pattern).firstMatch(rest);
    if (match == null) return false;
    rest = rest.replaceRange(
        match.start, match.end, ' $gap ${match[1]!.trim()} $gap ');
    return true;
  }

  /// "Two weeks from Monday", "2 days before Friday".
  DateTime? _day() {
    final distance = read(
        '\\b(?:the )?(?:$_count )?(day|week)s? (from|after|before) '
        '(?=(?:the |next |this |'
        'coming )?(?:$_anyDay|tomorrow|today|\\d{1,2}(?:st|nd|rd|th)?(?: of)? '
        '(?:$_months)|(?:$_months) \\d)\\b)',
        (m) =>
            _number(m[1] ?? 'one') *
            (m[2]!.toLowerCase() == 'week' ? 7 : 1) *
            (m[3]!.toLowerCase() == 'before' ? -1 : 1));
    final day = _namedDay();
    if (distance == null) return day;
    if (day == null) {
      _isGuess = true;
      return null;
    }
    return DateTime(day.year, day.month, day.day + distance);
  }

  DateTime? _namedDay() {
    final later = read(
        "\\b(?:in|after|within) $_count (days?|weeks?|months?)\\b(?! \\w+ing\\b)"
        "(?:(?:'s?)? time\\b)?"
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
        read("\\b(?:$_before|for |due )?$words\\b(?!'s)", (m) {
          // At half past midnight, "tomorrow" is often the coming morning.
          if (days > 0 && _isAfterMidnight) _isGuess = true;
          _checkIsWhole(m);
          return _inDays(days);
        });
    return on('(?:the )?day after tomorrow', 2) ??
        on('tomorrow', 1) ??
        on('(?:later )?today', 0) ??
        read('\\b(?:the )?day after$_pause', (_) {
          _isGuess = true;
          return _inDays(2);
        }) ??
        _weekdayAndDate() ??
        _weekdayAhead() ??
        read(r'\b(?:by )?next week\b', (_) {
          _isGuess = true;
          return _inDays(7);
        });
  }

  bool get _isAfterMidnight => now.hour < 4;

  DateTime _inMonths(int months) {
    final last = DateTime(now.year, now.month + months + 1, 0);
    return now.day > last.day
        ? last
        : DateTime(now.year, now.month + months, now.day);
  }

  /// "Slides for Friday" are for that day, "a gift for Friday dinner" is a
  /// gift for a dinner.
  void _checkIsWhole(RegExpMatch m) {
    if (m[0]!.toLowerCase().startsWith('for ') &&
        caseless('^(?: $_parts)? (?!(?:at|by|from|in|with|and|to)\\b)[a-z]')
            .hasMatch(rest.substring(m.end))) {
      _isGuess = true;
    }
  }

  /// "Study for SAT"
  bool _isAbbreviation(String? word) =>
      word != null && word == word.toUpperCase() && text != text.toUpperCase();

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
            "(?:(?:the )?($_dayNames)|($_shortDays))\\b(?!'s)", (m) {
          if (_isAbbreviation(m[3])) return null;
          _checkIsWhole(m);
          return ahead(m[2] ?? m[3]!, isNext: m[1]!.toLowerCase() == 'next');
        }) ??
        // On its own only at an end of the sentence or next to a time, so
        // that "Black Friday sale" stays a title.
        read(
            "(?<!black |good |last |past |previous )\\b($_dayNames)\\b(?!'s)"
            '(?=\\s*(?:\$|[,.$gap]|at\\b|by\\b|from\\b|\\d|$_parts\\b))'
            "|(?:^|(?<=\\bremind me ))($_dayNames)\\b(?!'s)",
            (m) => ahead(m[1] ?? m[3]!)) ??
        // "Call the bank Friday about the loan"
        read(
            '(?<!\\b(?:the|an?|black|good|last|past|previous) )'
            '\\b($_dayNames)(?= (?:about|for)\\b)', (m) {
          // "Plan Friday for the team"
          if (!rest.substring(0, m.start).trim().contains(' ')) _isGuess = true;
          return ahead(m[1]!);
        }) ??
        // "Dentist mon 10am"
        read(
            "(?<!\\b(?:the|an?|my|he|she|it|we|they|i|last) )\\b($_shortDays)\\b"
            '(?=\\s*(?:(?:at )?\\d|$_parts\\b|(\$|[,.])))', (m) {
          if (_isAbbreviation(m[1])) return null;
          // "He got up and sat."
          if (m[3] != null) _isGuess = true;
          return ahead(m[1]!);
        });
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

  /// "Friday the 13th", "Friday, 13 March". The two have to agree.
  DateTime? _weekdayAndDate() {
    DateTime? check(DateTime? date, String weekday) {
      if (date?.weekday != _weekday(weekday)) _isGuess = true;
      return date;
    }

    const lead = '(?:$_before|on |due |for |this )?';
    final day = read(
        '\\b$lead($_dayNames|$_shortDays),? (?:the )?$_ordinal\\b'
        '(?! (?:of )?(?:$_months)\\b)',
        (m) => check(_ahead(int.parse(m[2]!), null), m[1]!));
    if (day != null) return day;
    final date = _date();
    if (date == null) return null;
    read('\\b$lead($_dayNames|$_shortDays)\\b,?(?=\\s*$gap)',
        (m) => check(date, m[1]!));
    return date;
  }

  DateTime? _date() {
    DateTime? next(int day, int month, String? year) {
      if (year == null) {
        final date = _ahead(day, month);
        // "By June 5" on the 10th of June hardly means next year.
        if (date != null && date.difference(now).inDays > 330) _isGuess = true;
        return date;
      }
      final date = DateTime(2000 + int.parse(year) % 1000, month, day);
      return date.month == month && date.day == day ? date : null;
    }

    const lead = '(?:$_before|on |due )?(?:the )?';
    const year = r'(?:,? (20\d{2}))?';
    const number = r'(\d{1,2})(?:st|nd|rd|th)?';
    return read('\\b(?:$lead)(20\\d{2})-(\\d{1,2})-(\\d{1,2})\\b',
            (m) => next(int.parse(m[3]!), int.parse(m[2]!), m[1])) ??
        read('\\b$lead($_ordinalWords) of ($_months)$year\\b',
            (m) => next(_dayOfMonth(m[1]!), _month(m[2]!), m[3])) ??
        read(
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
            '\\b(?:on|by|before|due|due on|until|till) (?:the )?'
            '(\\d{1,2}(?:st|nd|rd|th)|$_ordinalWords)$_pause',
            (m) => _ahead(_dayOfMonth(m[1]!), null));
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
      if (_isAfterMidnight) _isGuess = true;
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

  /// "The Midnight Library" is a book, "midnight blue" a colour.
  void _checkIsTime(RegExpMatch m) {
    if (!m[0]!.contains(' ') &&
        caseless('^ (?!(?:$_pause|and|to|with|for)\\b)[a-z]')
            .hasMatch(rest.substring(m.end))) {
      _isGuess = true;
    }
  }

  /// "03:30" can also be typed for the afternoon.
  _Clock? _on24Hours(int hour, int minute) {
    if (minute > 59) return null;
    if (!isAlarm && hour > 0 && (hour < 5 || _isWork && hour < 7)) {
      _isGuess = true;
    }
    return _exact(hour, minute);
  }

  _Clock? _clock(String? part, {DateTime? day, Recurrence? rule}) {
    _Clock? face(String hour, [String? minute, String? half]) =>
        _face(_number(hour), _number(minute ?? '0'), half, part);

    final named = (day == null
            ? null
            : read('\\b(?:$_before)?(?:this|the same|same) time\\b',
                (_) => _exact(now.hour, now.minute))) ??
        read('\\b$_before?(?:12 )?(?:noon|midday)\\b', (m) {
          _checkIsTime(m);
          return _exact(12);
        }) ??
        read('\\b$_before?(?:12 )?midnight\\b', (m) {
          _checkIsTime(m);
          return (hour: 0, minute: 0, isExact: true, isNextDay: true);
        }) ??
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
            (m) {
          // "06:30" is how a clock with 24 hours shows it.
          return m[1]!.startsWith('0') && part == null && _mayBeMorning
              ? _on24Hours(int.parse(m[1]!), int.parse(m[2]!))
              : face(m[1]!, m[2]);
        }) ??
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
    // Late in the evening, "at night" can be now or tomorrow.
    final isNow = part != 'morning' &&
        day == null &&
        rule == null &&
        now.hour >= (part == 'afternoon' ? 15 : 18);
    if (_isVague || isNow) _isGuess = true;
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
        '(?<![\\d:./-])(?:\\b(from |between |at ))?$time '
        '?(-|–|to|till|until|and) ?$time(?![\\d/:-])(?! ?$_units)', (m) {
      final lead = m[1]?.trim().toLowerCase();
      // "At 8 am and 8 pm" are two times.
      if (m[5]!.toLowerCase() == 'and' && lead != 'between') return null;
      // "At 10 to 5" is ten minutes before.
      if (lead == 'at' && m[4] == null) _isGuess = true;
      final hasSign = m[4] != null || m[8] != null;
      final hasMinutes = m[3] != null || m[7] != null;
      // "From room 10 to 11:30"
      if (lead == null && hasMinutes && (m[3] == null || m[7] == null)) {
        if (caseless(r'\bon$')
            .hasMatch(rest.substring(0, m.start).trimRight())) {
          return null;
        }
        if (m[5]!.length > 1 && !hasSign) _isGuess = true;
      }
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
      if (!start.isExact && part == null) {
        // "9:00-17:00" is written on a clock with 24 hours.
        start = m[4] == null && (m[2]!.startsWith('0') || endHour > 12)
            ? _on24Hours(startHour, startMinute) ?? start
            : _asNamed(start);
      }
      if (!start.isExact) {
        if (_isOpen(start.hour)) _isGuess = true;
        start = _usual(start);
      }
      var end = _face(endHour, endMinute, m[8], null);
      if (end == null) return null;
      if (m[8] == null && endHour <= 12) {
        final morning = _exact(endHour % 12, endMinute);
        final evening = _exact(endHour % 12 + 12, endMinute);
        // "From 9 pm to 6" ends on the next morning.
        end = minutes(morning) < minutes(start) &&
                minutes(evening) > minutes(start)
            ? evening
            : morning;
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
  Duration? readLength() => read('\\bfor ($_span)\\b', (m) => _length(m[1]!));

  // ── Morning or evening ────────────────────────────────────────────────────

  /// Whether one of [words] is what happens, as in "dinner with Asha", and
  /// not a part of something else, as in "dinner ingredients".
  bool _isAbout(String words) =>
      _says('\\b(?:$words)\\b(?=\\s*(?:\$|[,.;!?\\d]|'
          '(?:with|at|on|in|for|by|from|to|and|this|next|after|before|is|near|'
          'tomorrow|today|tonight|every|$_anyDay)\\b))');

  static const _eveningWords =
      'dinner|supper|party|movie|film|concert|drinks|reception|'
      'bed|bedtime|sleep';
  late final bool _isEvening = _isAbout(_eveningWords);
  late final bool _isMorning =
      !_isEvening && _isAbout('breakfast|jogging|sunrise|morning');

  late final bool _isWork = _says(
      r'\b(?:class|exam|lecture|school|college|office|interview|meeting)\b');
  late final bool _isTravel = _says(r'\b(?:flight|train|bus|cab|taxi)\b');

  static final _partInName = caseless(r'\b(morning|afternoon|evening|night)\b');

  bool get _mayBeMorning =>
      !_isEvening &&
      const [null, 'morning']
          .contains(_partInName.firstMatch(text)?[1]?.toLowerCase());

  /// "Morning walk at 6", "take the night pill at 10": the name says which
  /// half of the day is meant. In "print the morning report at 5" it does not.
  _Clock _asNamed(_Clock clock) {
    final word = _partInName.firstMatch(text);
    if (word == null || clock.isExact) return clock;
    final named =
        _face(clock.hour, clock.minute, null, word[1]!.toLowerCase())!;
    final isWhole = caseless(r'^(?:remind me (?:to|about|of|for) )?'
            r'(?:(?:take|do|have|go (?:for|on)|start|attend|my|the|an?) )*$')
        .hasMatch(text.substring(0, word.start));
    if (isWhole || named.hour == _usual(clock).hour) return named;
    _isGuess = true;
    return clock;
  }

  /// People do things at 7 in the morning and at 7 in the evening, and travel
  /// at any hour.
  bool _isOpen(int hour) =>
      _isTravel || !_isEvening && !_isMorning && hour >= 6 && hour <= 8;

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
    if (!isAlarm &&
        (_isEvening ? hour >= 10 : isMorning && _says(_eveningWords))) {
      _isGuess = true;
    }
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

    final (am, pm) = (clock.hour % 12, clock.hour % 12 + 12);
    if (repeats || day != null && day != dayOf(now)) {
      // An alarm at 2 can be for the night or for a nap.
      if (isAlarm ? clock.hour <= 3 || clock.hour == 12 : _isOpen(clock.hour)) {
        _isGuess = true;
      }
      return on(day ?? now, _usual(clock).hour);
    }

    final ahead = [
      for (final days in [0, if (day == null) 1])
        for (final hour in [am, pm])
          if (on(now, hour, days) case final t
              when t.isAfter(now) && _isLikely(clock.hour, t))
            t,
    ];
    if (ahead.isEmpty) return on(now, _usual(clock).hour);
    final first = ahead.first;
    // Noon or midnight?
    if (clock.hour == 12 && !isAlarm && (_isEvening || now.hour >= 18)) {
      _isGuess = true;
    }
    if (isAlarm) {
      // In the afternoon, "wake me at 5" may be the end of a nap.
      final other = on(now, pm);
      if (first.hour == am &&
          other.isAfter(now) &&
          other.isBefore(first) &&
          other.difference(now) < const Duration(hours: 6)) {
        _isGuess = true;
      }
    } else if (!_isEvening &&
            (first.hour >= (_isWork ? 20 : 22) ||
                // "At 9" can be tomorrow morning, "today at 9" cannot.
                first.hour == 21 && day == null) ||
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
