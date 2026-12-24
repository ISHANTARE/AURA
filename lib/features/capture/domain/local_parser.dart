import '../../items/domain/item_draft.dart';
import '../../items/domain/item_service.dart';
import '../../items/domain/item_time.dart';
import '../../items/domain/recurrence.dart';
import 'capture_action.dart';

/// Understands simple English sentences on the phone, without AI.
///
/// It leaves a date empty rather than guess one. [now] is when the user spoke.
Understanding parseLocally(
  String text, {
  required DateTime now,
  List<String> workspaces = const [],
}) =>
    _Parser(text.trim(), now, workspaces).parse();

RegExp _re(String pattern) => RegExp(pattern, caseSensitive: false);

const _days = {
  'monday': 1,
  'tuesday': 2,
  'wednesday': 3,
  'thursday': 4,
  'friday': 5,
  'saturday': 6,
  'sunday': 7,
};
const _months = [
  'jan(?:uary)?',
  'feb(?:ruary)?',
  'mar(?:ch)?',
  'apr(?:il)?',
  'may',
  'june?',
  'july?',
  'aug(?:ust)?',
  'sep(?:t(?:ember)?)?',
  'oct(?:ober)?',
  'nov(?:ember)?',
  'dec(?:ember)?',
];
const _numbers = {
  'a': 1,
  'an': 1,
  'one': 1,
  'two': 2,
  'three': 3,
  'four': 4,
  'five': 5,
  'ten': 10,
  'fifteen': 15,
  'twenty': 20,
  'thirty': 30,
};
final _dayNames = _days.keys.join('|');
final _count = '(\\d{1,3}|${_numbers.keys.join('|')})';

class _Parser {
  _Parser(this.original, this.now, this.workspaces) : rest = original;

  final String original;
  final DateTime now;
  final List<String> workspaces;

  /// The sentence without the parts that were understood. In the end, it is
  /// the title.
  String rest;

  /// Takes [pattern] out of the sentence.
  RegExpMatch? _take(String pattern) {
    final match = _re(pattern).firstMatch(rest);
    if (match != null) {
      rest = '${rest.substring(0, match.start)} ${rest.substring(match.end)}';
    }
    return match;
  }

  Understanding parse() {
    final workspace = _re(r'^(?:please )?(?:create|add|make|new)(?: an?)?'
            r'(?: new)? workspace(?: named| called| for)? (.+)$')
        .firstMatch(original);
    if (workspace != null) {
      return Understanding(CreateWorkspace(_title(workspace[1]!)),
          isSure: true);
    }

    final deletion = _re(r'^(?:please )?(?:delete|remove|cancel)(?: the| my)?'
            r'(?: (task|reminder|event|note|alarm|workspace))?'
            r'(?: named| called| to)? (.+)$')
        .firstMatch(original);
    if (deletion != null) {
      return Understanding(
        DeleteByName(
          deletion[1]?.toLowerCase() == 'workspace'
              ? DeleteKind.workspace
              : DeleteKind.item,
          deletion[2]!.replaceAll(_re(r'[.!]+$'), '').trim(),
        ),
        isSure: false,
      );
    }

    if (_re(r"^(?:what|when|where|who|why|how|which|do i|did i|am i|is there|"
            r"are there|show me|tell me)\b")
        .hasMatch(original)) {
      return const Understanding(NotAnAction(), isSure: false);
    }

    final note = _re(r'^(?:just |please )?(?:note(?: down)?|take a note|'
            r'(?:add|make|write)(?: down)?(?: an?)? note)'
            r'(?: that| about| to|:)*\s+(.+)$')
        .firstMatch(original);
    if (note != null) {
      final text = _title(note[1]!);
      return _item(ItemDraft(
        type: ItemType.note,
        title: text.length > 60 ? '${text.substring(0, 57)}...' : text,
        notes: text.length > 60 ? text : null,
      ));
    }
    return _taskOrAlarm();
  }

  Understanding _taskOrAlarm() {
    final isAlarm = _take(r'\b(?:please )?(?:set|add|create)(?: me)?(?: an?)?'
                r'(?: new)? alarm\b|\bwake me(?: up)?\b|^alarm\b') !=
            null ||
        _re(r'\balarm\b').hasMatch(original);
    final isUrgent = _take(r'^urgent\b[:, ]*|[, ]*\burgent(?:ly)?\b') != null ||
        _re(r'\bimportant\b').hasMatch(original);

    var recurrence = _repetition();
    final relative = _relative();
    var day = relative == null ? _day() : null;
    final clock = relative == null ? _clock(isAlarm: isAlarm) : null;

    DateTime? time = relative?.time;
    var allDay = relative?.isDay ?? false;
    if (clock != null) {
      final base = day ?? now;
      time =
          DateTime(base.year, base.month, base.day, clock.hour, clock.minute);
      if (day == null && !time.isAfter(now)) {
        // 9 can still mean this evening, "9 am" cannot.
        final evening = time.add(const Duration(hours: 12));
        time = clock.isExact ||
                isAlarm ||
                !evening.isAfter(now) ||
                evening.day != now.day
            ? DateTime(
                now.year, now.month, now.day + 1, clock.hour, clock.minute)
            : evening;
      }
    } else if (day != null) {
      time = endOfDay(day);
      allDay = true;
    } else if (recurrence != null && time == null) {
      time = endOfDay(now);
      allDay = true;
    }
    if (time != null && recurrence != null) {
      time = recurrence.firstFrom(allDay ? dayOf(now) : now, time: time);
    }

    final workspace = _workspace();
    var title = _title(rest);
    if (isAlarm && (title.isEmpty || _re(r'^(?:for|at|on)$').hasMatch(title))) {
      title = 'Alarm';
    }
    if (title.isEmpty) title = _title(original);
    return _item(
      ItemDraft(
        type: isAlarm ? ItemType.alarm : ItemType.task,
        title: title,
        time: isAlarm && allDay ? null : time,
        allDay: !isAlarm && allDay,
        recurrence: recurrence,
        priority: isUrgent ? ItemPriority.high : ItemPriority.medium,
      ),
      workspace: workspace,
      isSure: isAlarm
          ? time != null && !allDay
          // "Remind me" without a time is a question to the user.
          : time != null || !_re(r'\bremind\b').hasMatch(original),
    );
  }

  Understanding _item(ItemDraft draft,
          {String? workspace, bool isSure = true}) =>
      Understanding(
        CreateItem(
          ItemDraft(
            type: draft.type,
            title: draft.title,
            notes: draft.notes,
            time: draft.time,
            allDay: draft.allDay,
            recurrence: draft.recurrence,
            priority: draft.priority,
            transcript: original,
          ),
          workspaceName: workspace,
        ),
        isSure: isSure,
      );

  Recurrence? _repetition() {
    if (_take(r'\b(?:every ?day|each day|daily)\b') != null) {
      return Recurrence.daily;
    }
    if (_take(r'\b(?:on |every )?(?:weekdays?|working days?)\b') != null) {
      return Recurrence.weekly([1, 2, 3, 4, 5]);
    }
    if (_take(r'\b(?:on weekends|every weekend)\b') != null) {
      return Recurrence.weekly([6, 7]);
    }
    final days = _take('\\b(?:every|each) (?:$_dayNames)s?'
        '(?:(?:,? and |, ?| )(?:$_dayNames)s?)*\\b');
    if (days != null) {
      return Recurrence.weekly([
        for (final name in _re(_dayNames).allMatches(days[0]!))
          _days[name[0]!.toLowerCase()]!,
      ]);
    }
    final month = _take(r'\b(?:every month|monthly)'
        r'(?: on (?:the )?(\d{1,2})(?:st|nd|rd|th)?)?\b');
    if (month != null) {
      final day = int.tryParse(month[1] ?? '') ?? now.day;
      if (day >= 1 && day <= 31) return Recurrence.monthly(day);
    }
    if (_take(r'\b(?:every week|weekly)\b') != null) {
      return Recurrence.weekly([now.weekday]);
    }
    return null;
  }

  /// "In 20 minutes", "in 3 days".
  ({DateTime time, bool isDay})? _relative() {
    if (_take(r'\b(?:in|after) half an hour\b') != null) {
      return (time: now.add(const Duration(minutes: 30)), isDay: false);
    }
    final match = _take('\\b(?:in|after) $_count '
        r'(min(?:ute)?s?|hours?|hrs?|days?|weeks?)\b');
    if (match == null) return null;
    final word = match[1]!.toLowerCase();
    final n = int.tryParse(word) ?? _numbers[word]!;
    final unit = match[2]!.toLowerCase();
    if (unit.startsWith('min')) {
      return (time: now.add(Duration(minutes: n)), isDay: false);
    }
    if (unit.startsWith('h')) {
      return (time: now.add(Duration(hours: n)), isDay: false);
    }
    final days = unit.startsWith('w') ? 7 * n : n;
    return (
      time: endOfDay(DateTime(now.year, now.month, now.day + days)),
      isDay: true,
    );
  }

  DateTime? _day() {
    DateTime inDays(int n) => DateTime(now.year, now.month, now.day + n);

    if (_take(r'\b(?:the )?day after tomorrow\b') != null) return inDays(2);
    if (_take(r'\btomorrow\b') != null) return inDays(1);
    if (_take(r'\btoday\b') != null) return inDays(0);
    // "Tonight" and "this evening" also give a time, see [_clock].
    if (_re(r'\b(?:tonight|this (?:morning|afternoon|evening))\b')
        .hasMatch(rest)) {
      return inDays(0);
    }

    final month = _months.join('|');
    final date = _take('\\b(?:on )?(?:the )?(\\d{1,2})(?:st|nd|rd|th)?'
            '(?: of)? ($month)\\b') ??
        _take('\\b(?:on )?($month) (\\d{1,2})(?:st|nd|rd|th)?\\b');
    if (date != null) {
      final dayFirst = int.tryParse(date[1]!) != null;
      final day = int.parse(date[dayFirst ? 1 : 2]!);
      final name = date[dayFirst ? 2 : 1]!;
      final number =
          _months.indexWhere((m) => _re('^(?:$m)\$').hasMatch(name)) + 1;
      var result = DateTime(now.year, number, day);
      if (result.month != number) return null; // 31 February
      if (result.isBefore(dayOf(now))) {
        result = DateTime(now.year + 1, number, day);
      }
      return result;
    }

    final weekday = _take('\\b(on|next|this|coming|by) ($_dayNames)\\b');
    if (weekday != null) {
      final wanted = _days[weekday[2]!.toLowerCase()]!;
      final ahead = (wanted - now.weekday) % 7;
      // On a Thursday, "Thursday" is a week away.
      return inDays(ahead == 0 ? 7 : ahead);
    }
    if (_take(r'\bnext week\b') != null) return inDays(7);
    return null;
  }

  ({int hour, int minute, bool isExact})? _clock({required bool isAlarm}) {
    ({int hour, int minute, bool isExact}) at(int h, [int m = 0]) =>
        (hour: h, minute: m, isExact: true);

    final part = _take(r'\b(?:in the |this |at |for )?'
            r'(morning|afternoon|evening|tonight|night)\b')?[1]
        ?.toLowerCase();
    // With am or pm, or with minutes, a number is surely a time.
    final match = _take(r'\b(?:at |for |by |from )?(\d{1,2})(?:[:.](\d{2}))? ?'
            r'(a\.?m\b\.?|p\.?m\b\.?)') ??
        _take(r'\b(?:at |for |by |from )?(\d{1,2}):(\d{2})()\b') ??
        _take(isAlarm
            ? r"\b(?:at |for |by )?(\d{1,2})(?:[.](\d{2}))?()(?: o'?clock)?\b"
            : r"\bat (\d{1,2})(?:[.](\d{2}))?()(?: o'?clock)?\b");
    if (match != null) {
      final h = int.parse(match[1]!);
      final m = int.tryParse(match[2] ?? '') ?? 0;
      if (h <= 23 && m <= 59) {
        final half = match[3]!.toLowerCase();
        if (half.isNotEmpty && h >= 1 && h <= 12) {
          return at(h % 12 + (half.startsWith('p') ? 12 : 0), m);
        }
        if (h > 12 || h == 0) return at(h, m);
        if (part != null) {
          return at(part == 'morning' ? h % 12 : h % 12 + 12, m);
        }
        // Alarms are mostly for the morning, everything else for the day.
        final isMorning = isAlarm ? h >= 4 && h < 12 : h >= 8 && h < 12;
        return (
          hour: isMorning ? h : h % 12 + 12,
          minute: m,
          isExact: false,
        );
      }
    }
    if (_take(r'\b(?:at )?(?:noon|midday)\b') != null) return at(12);
    if (_take(r'\b(?:at )?midnight\b') != null) return at(0);
    return switch (part) {
      'morning' => at(9),
      'afternoon' => at(15),
      'evening' => at(18),
      'tonight' || 'night' => at(20),
      _ => null,
    };
  }

  String? _workspace() {
    for (final name in workspaces) {
      // A short name such as "IT" is also a common word.
      final pattern = RegExp('\\b${RegExp.escape(name)}\\b',
          caseSensitive: name.length <= 3);
      if (pattern.hasMatch(original)) return name;
    }
    return null;
  }

  static final _opening = _re(r'^(?:please |can you |could you )*'
      r'(?:remind me(?: to| about| that)?|'
      r"(?:i (?:need|have|want) to|i must|i'?ve got to|don'?t forget to|"
      r'remember to)|'
      r'(?:add|create|make|new)(?: an?| the)?(?: new)? '
      r'(?:task|reminder|event|to-?do)(?: to| for| about|:)?)\b[:, ]*');

  static String _title(String text) {
    var title = text.replaceAll(_re(r'\s+'), ' ').trim();
    title = title.replaceFirst(_opening, '').trim();
    // What is left where a time was taken out.
    title = title
        .replaceAll(_re(r'^(?:[,.;:-]|\band\b|\bto\b|\bfor\b|\bat\b)+\s*'), '')
        .replaceAll(_re(r'[\s,;:.-]+$|\s+(?:at|on|by|for|in|the)$'), '')
        .trim();
    if (title.isEmpty) return '';
    return title[0].toUpperCase() + title.substring(1);
  }
}
