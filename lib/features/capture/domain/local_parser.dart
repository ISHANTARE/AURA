import '../../items/domain/item_draft.dart';
import '../../items/domain/item_service.dart';
import '../../items/domain/item_time.dart';
import '../../items/domain/recurrence.dart';
import 'capture_action.dart';

/// Understands simple English sentences on the phone, without AI.
///
/// Only words that were really understood leave the sentence, the rest is the
/// title. If a word about time is still in it, or something had to be
/// guessed, the user sees it before it is saved. [now] is when they spoke.
Understanding parseLocally(
  String text, {
  required DateTime now,
  List<String> workspaces = const [],
}) =>
    _Parser(text.trim().replaceAll('’', "'"), text.trim(), now, workspaces)
        .parse();

RegExp _re(String pattern) => RegExp(pattern, caseSensitive: false);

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
const _half = r"([ap])\.? ?m\b\.?";
const _before = '(?:at |by |before |after |around |about |from |until |till )';

/// Events are named by what they are, tasks by what to do.
const _event = "(?:(?:a|an|the|my|our|team|project|client|staff|family|"
    "doctor'?s?|dentist'?s?|parent|job|online|zoom|final|mid-?term|maths?|"
    "physics|chemistry|biology|english|birthday|dinner|lunch|board|weekly) )*"
    "(?:meeting|appointment|exam|class|lecture|party|wedding|"
    "conference|concert|flight|webinar|seminar|workshop|ceremony|birthday|"
    "(?:test|interview)(?! (?:the|an?|my|our|if|whether|new)\\b))\\b";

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

/// A time of day. [isExact] is false if morning or evening was assumed.
/// [isNextDay] is true for the hours after midnight that belong to an evening.
typedef _Clock = ({int hour, int minute, bool isExact, bool isNextDay});

_Clock _exact(int hour, [int minute = 0]) =>
    (hour: hour, minute: minute, isExact: true, isNextDay: false);

class _Parser {
  _Parser(this.text, this.original, this.now, this.workspaces) : rest = text;

  final String text;

  /// Exactly what the user said.
  final String original;
  final DateTime now;
  final List<String> workspaces;

  /// The sentence, with [_gap] where something was understood.
  String rest;
  static const _gap = '\u0000';

  /// Something was assumed that the user should see.
  bool isGuess = false;

  /// Takes the first match of [pattern] out of the sentence that [read] can
  /// make sense of. Any other match stays where it is.
  T? _read<T extends Object>(
      String pattern, T? Function(RegExpMatch match) read) {
    for (final match in _re(pattern).allMatches(rest)) {
      final result = read(match);
      if (result == null) continue;
      rest = '${rest.substring(0, match.start)} $_gap '
          '${rest.substring(match.end)}';
      return result;
    }
    return null;
  }

  bool _take(String pattern) => _read(pattern, (_) => true) ?? false;

  // ── What kind of sentence ─────────────────────────────────────────────────

  Understanding parse() {
    // A dictated page is not one task, and would take long to search.
    if (text.length > 400) return _note(text, isSure: false);

    final workspace = _re(r'^(?:please )?(?:create|add|make|new)(?: an?)?'
            r'(?: new)? workspace(?: named| called| for)? (.+)$')
        .firstMatch(text);
    if (workspace != null) {
      return Understanding(CreateWorkspace(_title(workspace[1]!)),
          isSure: true);
    }

    final deletion = _re(r'^(?:please )?(?:delete|remove|cancel)(?: the| my)?'
            r'(?: (task|reminder|event|note|alarm|workspace))?'
            r'(?: named| called| to)? (.+)$')
        .firstMatch(text);
    if (deletion != null) {
      final kind = deletion[1]?.toLowerCase();
      return Understanding(
        DeleteByName(
          kind == 'workspace' ? DeleteKind.workspace : DeleteKind.item,
          deletion[2]!.replaceAll(_re(r'[.!]+$'), '').trim(),
          // "Cancel the subscription" is something to do.
          otherwise: kind == null ? _taskEventOrAlarm() : null,
        ),
        isSure: false,
      );
    }

    if (_re(r'^(?:what|when|where|who|why|how|which|do i|did i|am i|is there|'
            r'are there|show me|tell me)\b')
        .hasMatch(text)) {
      return const Understanding(NotAnAction(), isSure: false);
    }

    final note = _re(r'^(?:just |please )?(?:note(?: down)?(?: to self)?|'
                r'take a note|(?:add|make|write)(?: down)?(?: an?)? note)'
                r'(?: that| about| to|:)*\s+(.+)$')
            .firstMatch(text) ??
        _re(r'^remember that (.+)$').firstMatch(text);
    if (note != null) {
      return _note(_title(note[1]!), isSure: true);
    }
    return _taskEventOrAlarm();
  }

  Understanding _note(String words, {required bool isSure}) {
    final isLong = words.runes.length > 60;
    return Understanding(
      CreateItem(ItemDraft(
        type: ItemType.note,
        title:
            isLong ? '${String.fromCharCodes(words.runes.take(57))}...' : words,
        notes: isLong ? words : null,
        transcript: original,
      )),
      isSure: isSure,
    );
  }

  Understanding _taskEventOrAlarm() {
    final isAlarm = _take(r'\b(?:please )?(?:set|add|create)(?: me)?(?: an?)?'
            r'(?: new)? alarm\b|\bwake me(?: up)?\b|^alarm\b(?! clock)') ||
        _re(r'\balarm (?:at|for|in|on|every|tomorrow|\d)').hasMatch(text) &&
            !_re(r'\bfire alarm\b').hasMatch(text);
    final isUrgent = _take(r'^urgent\b[:, ]*|[, ]*\burgent(?:ly)?\b') ||
        _re(r'\bimportant\b').hasMatch(text);
    final lead = _read(
        '(?:,? ?(?:and )?)\\bremind me $_count (minutes?|mins?|hours?|days?) '
        '(?:before|earlier|in advance)\\b(?: it| that| the)?', (m) {
      final unit = m[2]!.toLowerCase();
      return _number(m[1]!) *
          (unit.startsWith('d')
              ? 1440
              : unit.startsWith('h')
                  ? 60
                  : 1);
    });

    // The order matters: "every Monday" before "Monday", "in 5 days" before
    // "at 5".
    String? part;
    var recurrence = _repetition((p) => part = p);
    final moment = _moment();
    part ??= _part();
    final day = moment == null ? _day() : null;
    if (recurrence != null && _isWeekly && day != null) {
      recurrence = Recurrence.weekly([day.weekday]);
    }
    final range = moment == null ? _range(part) : null;
    final clock =
        moment == null ? range?.$1 ?? _clock(part, isAlarm: isAlarm) : null;

    var time = moment;
    var allDay = false;
    if (clock != null) {
      time = _next(clock, day, isAlarm: isAlarm);
    } else if (time == null && (day != null || recurrence != null)) {
      time = endOfDay(day ?? now);
      allDay = true;
    }
    if (time != null && recurrence != null) {
      final from = day ?? (allDay ? dayOf(now) : now);
      time = recurrence.firstFrom(from, time: time);
    }
    if (time != null && !time.isAfter(now)) isGuess = true;

    var title = _title(rest);
    final event = _re('^$_event').firstMatch(title);
    final isEvent =
        !isAlarm && time != null && (event != null || range != null);
    DateTime? end;
    if (range != null && time != null) {
      end = _after(time, range.$2);
    } else if (isEvent && !allDay) {
      final length = _length();
      if (length != null) {
        end = time.add(length);
        title = _title(rest);
      }
    }
    if (isEvent) title = _capital(title.replaceFirst(_re('^(?:an?|the) '), ''));
    if (isAlarm && title.isEmpty) title = 'Alarm';
    if (title.isEmpty) title = _title(text);

    // An alarm needs a time that was said, not one that was assumed.
    final hasNoTime = isAlarm && (allDay || clock == null && moment == null);
    if (hasNoTime) time = null;
    final isOpenQuestion =
        time == null && (isAlarm || _re(r'\bremind\b').hasMatch(text));
    return Understanding(
      CreateItem(
        ItemDraft(
          type: isAlarm
              ? ItemType.alarm
              : isEvent
                  ? ItemType.event
                  : ItemType.task,
          title: title,
          time: time,
          end: end,
          allDay: allDay && !hasNoTime,
          recurrence: hasNoTime ? null : recurrence,
          priority: isUrgent ? ItemPriority.high : ItemPriority.medium,
          reminders: lead == null || time == null ? null : {lead},
          transcript: original,
        ),
        workspaceName: _workspace(),
      ),
      isSure: !isGuess && !isOpenQuestion && !_timeWords.hasMatch(title),
    );
  }

  /// Words about time that nothing above could read.
  static final _timeWords = _re(
      '\\b(?:(?:every|each) (?:\\d+|other|second|third|few|alternate|hour|day|'
      'week|month|year|$_parts|$_anyDay)|daily|weekly|monthly|yearly|annually|'
      'alternate days?|fortnight(?:ly)?|tomorrow|today|tonight|$_dayNames|'
      "\\d{1,2} ?(?:$_half|o'?clock)|\\d{1,2}:\\d{2}|half past|"
      'quarter (?:to|past)|midnight|weekend|'
      '(?:next|this|coming) (?:week|month|year)|'
      'end of (?:the )?(?:day|week|month|year)|'
      '\\d{1,2}(?:st|nd|rd|th)? (?:of )?(?:$_months)|(?:$_months) \\d{1,2}|'
      '(?:in|after) $_count (?:minutes?|hours?|days?|weeks?|months?))\\b');

  // ── Repetition ────────────────────────────────────────────────────────────

  /// "Every week" without a day. A day may follow somewhere else.
  bool _isWeekly = false;

  Recurrence? _repetition(void Function(String part) onPart) {
    final part =
        _read('\\b(?:every|each) $_parts\\b', (m) => m[1]!.toLowerCase());
    if (part != null) {
      onPart(part);
      return Recurrence.daily;
    }
    if (_take(r'\b(?:every ?day|each day|daily)\b')) return Recurrence.daily;
    if (_take(r'\b(?:on |every )?(?:weekdays?|working days?)\b')) {
      return Recurrence.weekly([1, 2, 3, 4, 5]);
    }
    if (_take(r'\b(?:on (?:the )?weekends|every weekend)\b')) {
      return Recurrence.weekly([6, 7]);
    }
    final span = _read(
        '\\b(?:every |each |on |from )?($_dayNames|$_shortDays)'
        '(?: ?- ?| to | through )($_dayNames|$_shortDays)\\b', (m) {
      final (first, last) = (_weekday(m[1]!), _weekday(m[2]!));
      return Recurrence.weekly([
        for (var i = 0; i <= (last - first) % 7; i++) (first - 1 + i) % 7 + 1,
      ]);
    });
    if (span != null) return span;

    const list = '$_anyDay(?:(?:,? and |, ?| )$_anyDay)*';
    Recurrence days(RegExpMatch m) => Recurrence.weekly([
          for (final name
              in _re('\\b(?:$_dayNames|$_shortDays)').allMatches(m[0]!))
            _weekday(name[0]!),
        ]);
    final weekly = _read('\\b(?:every|each) $list\\b', days) ??
        _read(
            '\\b(?:on )?(?:$_dayNames)s(?:(?:,? and |, ?| )(?:$_dayNames)s)*\\b',
            days) ??
        _read('\\bon $_anyDay(?:(?:,? and |, ?| )$_anyDay)+\\b', days);
    if (weekly != null) return weekly;

    return _monthly() ??
        _read(r'\b(?:every week|weekly)\b(?! \w+ing\b)', (_) {
          _isWeekly = true;
          if (!_re('\\b$_anyDay\\b').hasMatch(rest)) isGuess = true;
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
    return _read('\\b(?:on )?(?:the )?last day of $month\\b',
            (_) => Recurrence.monthly(31)) ??
        _read(
            '\\b(?:on )?(?:the )?$number (?:day )?(?:of |in )?$month\\b', on) ??
        _read('\\b(?:$month|monthly) on (?:the )?$number\\b', on) ??
        _read('\\b(?:$month|monthly)\\b', (_) {
          isGuess = true;
          return Recurrence.monthly(now.day);
        });
  }

  // ── Days ──────────────────────────────────────────────────────────────────

  DateTime _inDays(int days) => DateTime(now.year, now.month, now.day + days);

  /// "In 20 minutes", "in an hour and a half".
  DateTime? _moment() {
    if (_take(r'\b(?:in|after) half an hour\b')) {
      return now.add(const Duration(minutes: 30));
    }
    return _read(
        '\\b(?:in|after) $_count (min(?:ute)?s?|hours?|hrs?)'
        '(?: and (a half)|(?: and)? $_count min(?:ute)?s?)?\\b', (m) {
      final isMinutes = m[2]!.toLowerCase().startsWith('m');
      if (isMinutes && (m[3] != null || m[4] != null)) return null;
      return now.add(Duration(
        minutes: _number(m[1]!) * (isMinutes ? 1 : 60) +
            (m[3] != null ? 30 : _number(m[4] ?? '0')),
      ));
    });
  }

  DateTime? _day() {
    final later = _read(
        '\\b(?:in|after) $_count (days?|weeks?|months?)\\b(?! \\w+ing\\b)',
        (m) {
      final n = _number(m[1]!);
      return switch (m[2]![0].toLowerCase()) {
        'd' => _inDays(n),
        'w' => _inDays(7 * n),
        _ => _inMonths(n),
      };
    });
    if (later != null) return later;

    DateTime? on(String words, int days) => _read(
        "\\b(?:$_before|for |due )?$words\\b(?!'s)", (_) => _inDays(days));
    final near = on('(?:the )?day after tomorrow', 2) ??
        on('tomorrow', 1) ??
        on('today', 0);
    if (near != null) return near;
    if (_isToday) return _inDays(0);

    return _date() ??
        _weekdayAhead() ??
        _read(r'\b(?:by )?next week\b', (_) {
          isGuess = true;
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
      if (days == 0 || isNext) isGuess = true;
      return _inDays(days == 0 ? 7 : days);
    }

    return _read(
            "\\b(on|next|this|coming|by|due|before|for|until) (?:the )?"
            "($_dayNames|$_shortDays)\\b(?!'s)",
            (m) => ahead(m[2]!, isNext: m[1]!.toLowerCase() == 'next')) ??
        // On its own only at an end of the sentence or next to a time, so
        // that "Black Friday sale" stays a title.
        _read(
            "(?<!black |good )\\b($_dayNames)\\b(?!'s)"
            '(?=\\s*(?:\$|[,.$_gap]|at\\b|by\\b|from\\b|\\d))|^($_dayNames)\\b(?!\'s)',
            (m) => ahead(m[1] ?? m[2]!));
  }

  DateTime? _date() {
    DateTime? next(int day, int month, String? year) {
      if (year != null) {
        final date = DateTime(int.parse(year), month, day);
        return date.month == month && date.day == day ? date : null;
      }
      // Up to eight years, for the 29th of February.
      for (var y = now.year; y <= now.year + 8; y++) {
        final date = DateTime(y, month, day);
        if (date.month != month || date.day != day) {
          if (month == 2 && day == 29) continue;
          return null;
        }
        if (!date.isBefore(dayOf(now))) return date;
      }
      return null;
    }

    const lead = '(?:$_before|on |due )?(?:the )?';
    const year = r'(?:,? (20\d{2}))?';
    return _read(
            '\\b$lead(\\d{1,2})(?:st|nd|rd|th)?(?: of)? ($_months)$year\\b',
            (m) => next(int.parse(m[1]!), _month(m[2]!), m[3])) ??
        _read(
            '\\b$lead($_months) (\\d{1,2})(?:st|nd|rd|th)?$year\\b'
            '(?! ?(?:[ap]\\.?m|:))',
            (m) => next(int.parse(m[2]!), _month(m[1]!), m[3])) ??
        _read(r'\b(?:on |by |due )?(\d{1,2})[/.-](\d{1,2})[/.-](20\d{2})\b',
            (m) {
          final (day, month) = (int.parse(m[1]!), int.parse(m[2]!));
          // The 5th of April in India, the 4th of May in America.
          if (day <= 12 && day != month) isGuess = true;
          return month > 12 ? null : next(day, month, m[3]);
        }) ??
        _read(
            '\\b(?:on|by|due) the (\\d{1,2})(?:st|nd|rd|th)\\b'
            '(?=\\s*(?:\$|[,.$_gap]|at\\b|by\\b|from\\b|\\d))', (m) {
          final day = int.parse(m[1]!);
          for (var i = 0; i < 3; i++) {
            final date = DateTime(now.year, now.month + i, day);
            if (date.day == day && !date.isBefore(dayOf(now))) return date;
          }
          return null;
        });
  }

  // ── Times ─────────────────────────────────────────────────────────────────

  bool _isToday = false;

  /// "In the evening", "tomorrow morning", "7 evening". Not the evening in
  /// "evening party".
  String? _part() {
    if (_read("\\b(?:for |by )?tonight\\b(?!'s)", (_) => true) != null) {
      _isToday = true;
      return 'night';
    }
    return _read('\\b(in the|this|at) $_parts\\b(?! \\w+ing\\b)', (m) {
          if (m[1]!.toLowerCase() == 'this') _isToday = true;
          return m[2]!.toLowerCase();
        }) ??
        _read('(?<=\\b(?:today|tomorrow|$_dayNames) )$_parts\\b',
            (m) => m[1]!.toLowerCase()) ??
        _read('(?<=\\d ?)$_parts\\b', (m) => m[1]!.toLowerCase()) ??
        _read('\\b$_parts(?= (?:at )?\\d{1,2}\\b)', (m) => m[1]!.toLowerCase());
  }

  static const _hour =
      '(\\d{1,2}|one|two|three|four|five|six|seven|eight|nine|ten|eleven|twelve)';

  /// Works out what [hour] on a clock face means.
  _Clock? _face(int hour, int minute, String? half, String? part,
      {bool isAlarm = false}) {
    if (hour > 23 || minute > 59) return null;
    if (half != null) {
      if (hour < 1 || hour > 12) return null;
      return _exact(hour % 12 + (half.toLowerCase() == 'p' ? 12 : 0), minute);
    }
    if (hour > 12 || hour == 0) return _exact(hour, minute);
    switch (part) {
      case 'morning':
        return _exact(hour % 12, minute);
      case 'afternoon' || 'evening':
        return _exact(hour % 12 + 12, minute);
      case 'night':
        // Twelve to four at night is after midnight.
        final isLate = hour == 12 || hour <= 4;
        return (
          hour: hour % 12 + (isLate ? 0 : 12),
          minute: minute,
          isExact: true,
          isNextDay: isLate,
        );
    }
    // Alarms are mostly for the morning, everything else for the day.
    final isMorning = isAlarm ? hour >= 4 && hour < 12 : hour >= 8 && hour < 12;
    return (
      hour: isMorning ? hour : hour % 12 + 12,
      minute: minute,
      isExact: false,
      isNextDay: false,
    );
  }

  _Clock? _clock(String? part, {required bool isAlarm}) {
    _Clock? face(String hour, [String? minute, String? half]) =>
        _face(_number(hour), _number(minute ?? '0'), half, part,
            isAlarm: isAlarm);

    final named =
        _read('\\b$_before?(?:12 )?(?:noon|midday)\\b', (_) => _exact(12)) ??
            _read('\\b$_before?(?:12 )?midnight\\b',
                (_) => (hour: 0, minute: 0, isExact: true, isNextDay: true)) ??
            _read(
                '\\b$_before?(half|quarter|$_count(?: minutes)?) past $_hour'
                '(?: ?$_half|\\b)', (m) {
              final minute = switch (m[1]!.toLowerCase()) {
                'half' => 30,
                'quarter' => 15,
                _ => _number(m[2]!),
              };
              return face(m[3]!, '$minute', m[4]);
            }) ??
            _read('\\b(?:at |by )?quarter to $_hour(?: ?$_half|\\b)', (m) {
              final next = face(m[1]!, null, m[2]);
              return next == null
                  ? null
                  : (
                      hour: (next.hour + 23) % 24,
                      minute: 45,
                      isExact: next.isExact,
                      isNextDay: next.isNextDay,
                    );
            });
    if (named != null) return named;

    // With am or pm, or with minutes, a number is surely a time.
    final sure = _read(
            '(?<![\\d:./])\\b$_before?(?:for )?$_hour(?:[:. ]?([0-5]\\d)|'
            ' (fifteen|thirty|forty[- ]five))? ?$_half',
            (m) => face(m[1]!, m[2] ?? m[3], m[4])) ??
        _read('(?<![\\d:./])\\b$_before?(?:for )?(\\d{1,2}):(\\d{2})\\b(?!:)',
            (m) => face(m[1]!, m[2])) ??
        _read("\\b$_before?$_hour ?o'?clock\\b", (m) => face(m[1]!));
    if (sure != null) return sure;

    final plain = isAlarm || part != null
        ? _read(
            '(?<![\\d:./])\\b$_before?(?:for )?(\\d{1,2})(?:\\.(\\d{2}))?\\b'
            '(?! ?(?:%|min|hour|day|week|month))',
            (m) => face(m[1]!, m[2]))
        : _read('\\b(?:at|by) (\\d{1,2})(?:\\.(\\d{2}))?\\b(?! ?%)', (m) {
            // "Look at 5 houses" is no time, but "at 9 submit the form" is.
            final isClear = m.start == 0 ||
                rest.contains(_gap) ||
                _re('^\\s*(?:\$|[,.!]|(?:sharp|to|for|with|and|on|in|from|'
                        'about|near|by|the|my)\\b)')
                    .hasMatch(rest.substring(m.end));
            final result = face(m[1]!, m[2]);
            if (result != null && !isClear) isGuess = true;
            return result;
          });
    if (plain != null) return plain;
    final spoken = _read(
        '\\bat $_hour(?: (fifteen|thirty|forty[- ]five))?'
        '(?=\\s*(?:\$|[,.$_gap]|and\\b|on\\b|for\\b|with\\b))',
        (m) => face(m[1]!, m[2]));
    if (spoken != null) return spoken;

    // A part of the day is no time for an alarm.
    if (isAlarm) return null;
    return switch (part) {
      'morning' => _exact(9),
      'afternoon' => _exact(15),
      'evening' => _exact(18),
      'night' => _exact(20),
      _ => null,
    };
  }

  /// "From 3 to 4 pm", "10:30 - 11:30". Needs a word or a sign that it is
  /// about time: "3 to 4 apples" is not.
  (_Clock, _Clock)? _range(String? part) {
    const time = r'(\d{1,2})(?:[:.](\d{2}))?(?: ?([ap])\.? ?m\b\.?)?';
    return _read(
        '\\b(from |between )?$time ?(?:-|–|to|till|until|and) ?$time(?!\\d)'
        '(?! ?(?:%|min|hour|day|week|month))', (m) {
      final hasSign = m[4] != null || m[7] != null;
      final hasMinutes = m[3] != null && m[6] != null;
      if (!hasSign && !hasMinutes && (m[1] == null || part == null)) {
        if (m[1] == null) return null;
        isGuess = true;
      }
      final endHour = int.parse(m[5]!);
      final startHour = int.parse(m[2]!);
      final startMinute = _number(m[3] ?? '0');
      final endMinute = _number(m[6] ?? '0');

      int minutes(_Clock c) => c.hour * 60 + c.minute;
      if (m[4] == null && m[7] != null && startHour <= 12) {
        final end = _face(endHour, endMinute, m[7], null);
        if (end == null) return null;
        // The later of the two that is still before the end.
        final morning = _exact(startHour % 12, startMinute);
        final evening = _exact(startHour % 12 + 12, startMinute);
        return (minutes(evening) < minutes(end) ? evening : morning, end);
      }
      final start = _face(startHour, startMinute, m[4], part);
      if (start == null) return null;
      var end = _face(endHour, endMinute, m[7], null);
      if (end == null) return null;
      if (m[7] == null && endHour <= 12) {
        final morning = _exact(endHour % 12, endMinute);
        end = minutes(morning) > minutes(start)
            ? morning
            : _exact(endHour % 12 + 12, endMinute);
      }
      return (start, end);
    });
  }

  Duration? _length() => _read(
      '\\bfor $_count (min(?:ute)?s?|hours?|hrs?)\\b',
      (m) => Duration(
          minutes:
              _number(m[1]!) * (m[2]!.toLowerCase().startsWith('m') ? 1 : 60)));

  /// When [clock] comes on [day], or next if no day was named.
  DateTime _next(_Clock clock, DateTime? day, {required bool isAlarm}) {
    DateTime on(DateTime day, [int days = 0]) =>
        DateTime(day.year, day.month, day.day + days, clock.hour, clock.minute);
    if (day != null) {
      if (clock.isNextDay) return on(day, 1);
      final time = on(day);
      final later = time.add(const Duration(hours: 12));
      // At seven in the evening, "today at 8" is not this morning.
      return !clock.isExact &&
              !time.isAfter(now) &&
              later.day == time.day &&
              later.isAfter(now)
          ? later
          : time;
    }
    final today = on(now);
    if (today.isAfter(now)) return today;
    // 9 can still mean this evening, "9 am" cannot.
    final evening = today.add(const Duration(hours: 12));
    return !clock.isExact &&
            !isAlarm &&
            evening.isAfter(now) &&
            evening.day == now.day
        ? evening
        : on(now, 1);
  }

  static DateTime _after(DateTime start, _Clock clock) {
    final end =
        DateTime(start.year, start.month, start.day, clock.hour, clock.minute);
    return end.isAfter(start)
        ? end
        : DateTime(
            start.year, start.month, start.day + 1, clock.hour, clock.minute);
  }

  // ── The rest ──────────────────────────────────────────────────────────────

  String? _workspace() {
    for (final name in workspaces) {
      // A short name such as "IT" is also a common word.
      final pattern = RegExp('\\b${RegExp.escape(name)}\\b',
          caseSensitive: name.length <= 3);
      if (pattern.hasMatch(text)) return name;
    }
    return null;
  }

  static final _opening = _re(r'^(?:(?:hey |hi |ok(?:ay)? )?aura\b[, ]*)?'
      r'(?:please |can you |could you )*'
      r'(?:remind me(?: to| about| that)?|'
      r"(?:i|we) (?:need|have|want) to|i must|i'?ve (?:got )?to|don'?t forget to|"
      r'remember to|'
      r'(?:add|create|make|new|set)(?: an?| the)?(?: new)? '
      r'(?:task|reminder|event|to-?do)(?: to| for| about|:)?)\b[:, ]*');

  /// "Schedule a meeting" adds the meeting. "Book" is something to do.
  static final _scheduling = _re('^(?:schedule|set up|add|create|'
      "i have|there is|there's) (?=$_event)");

  static String _title(String text) {
    // A small word that led to what was taken out goes with it.
    final joint = _re('\\b(?:by|for|from|until|till|before|of|due|starting|'
        'and|,)\\s*(?=$_gap)');
    var title = text.replaceAll(_re(r'\s+'), ' ').trim();
    for (var before = ''; before != title;) {
      before = title;
      title = title
          .replaceAll(joint, '')
          .replaceAll(_re('$_gap\\s*(?=$_gap)'), '')
          .replaceFirst(_re('^[\\s$_gap,.;:-]+(?:(?:and|to|for|at)\\b)?'), '')
          .replaceFirst(_re('^(?:to|and) (?=\\w)'), '')
          .replaceFirst(_opening, '')
          .replaceFirst(_scheduling, '')
          .trim();
    }
    title = title
        .replaceAll(_gap, ' ')
        .replaceAll(_re(r'\s+'), ' ')
        .replaceAll(_re(r'\s+(?=[,.;:])'), '')
        .replaceAll(_re(r'[\s,;:.-]+$'), '')
        .trim();
    return _capital(title);
  }

  static String _capital(String text) =>
      text.isEmpty ? '' : text[0].toUpperCase() + text.substring(1);
}
