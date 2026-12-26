import '../../items/domain/item_draft.dart';
import '../../items/domain/item_time.dart';
import 'capture_action.dart';
import 'spoken_time.dart';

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
    _Parser(_plain(text.trim().replaceAll('’', "'")), text.trim(), now,
            workspaces)
        .parse();

/// "Can you please remind me to call?" says "remind me to call".
String _plain(String text) {
  final command = text.replaceFirst(
      caseless(r'^(?:(?:(?:hey |hi |ok(?:ay)? )?aura|please|pls|plz|kindly)\b'
          r'[,!: ]*)+'),
      '');
  final question = caseless(r'^(?:can|could|will|would) you '
          r'(?:please |pls |kindly )?((?:remind|notify|alert|wake|get me up|set|'
          r'add|create|make|schedule|put|note|write|save|give me|tell me to|'
          r'delete|remove|cancel)\b.+?)[?\s]*$')
      .firstMatch(command);
  return (question?[1] ?? (command.isEmpty ? text : command))
      // "Set a daily reminder to" says "set a reminder daily to".
      .replaceFirstMapped(
          caseless('^($_add(?: an?| the| my)?)(?: new)? '
              r'(daily|every ?day|weekly|monthly) (task|reminder|event|to-?do)\b'),
          (m) => '${m[1]} ${m[3]} ${m[2]}');
}

const _add = '(?:add|create|make|new|set(?: up)?|schedule|give me|send me)';

/// Events are named by what they are, tasks by what to do.
const _event = "(?:(?:a|an|the|my|our|team|project|client|staff|family|"
    "doctor'?s?|dentist'?s?|parent|job|online|zoom|final|mid-?term|maths?|"
    "physics|chemistry|biology|english|birthday|dinner|lunch|board|weekly) )*"
    "(?:meeting|appointment|exam|class|lecture|party|wedding|"
    "conference|concert|flight|webinar|seminar|workshop|ceremony|birthday|"
    "(?:test|interview)(?! (?:the|an?|my|our|if|whether|new)\\b))\\b";

class _Parser {
  _Parser(this.text, this.original, this.now, this.workspaces);

  final String text;

  /// Exactly what the user said.
  final String original;
  final DateTime now;
  final List<String> workspaces;

  // ── What kind of sentence ─────────────────────────────────────────────────

  Understanding parse() {
    // A dictated page is not one task, and would take long to search.
    if (text.length > 400) return _note(original, isSure: false);

    final workspace = caseless(r'^(?:create|add|make|new)(?: an?)?'
            r'(?: new)? workspace(?: named| called| for)? (.+)$')
        .firstMatch(text);
    if (workspace != null) {
      return Understanding(CreateWorkspace(_title(workspace[1]!)),
          isSure: true);
    }

    final deletion = caseless(r'^(?:delete|remove|cancel)(?: the| my)?'
            r'(?: (task|reminder|event|note|alarm|workspace))?'
            r'(?: named| called| to)? (.+)$')
        .firstMatch(text);
    if (deletion != null) {
      final kind = deletion[1]?.toLowerCase();
      return Understanding(
        DeleteByName(
          kind == 'workspace' ? DeleteKind.workspace : DeleteKind.item,
          deletion[2]!.replaceAll(caseless(r'[.!]+$'), '').trim(),
          // "Cancel the subscription" is something to do.
          otherwise: kind == null ? _taskEventOrAlarm() : null,
        ),
        isSure: false,
      );
    }

    // "When is my exam?", not "when I get home, call John".
    const verb = '(?:is|are|was|were|do|does|did|will|can|should|have|has)';
    if (caseless("^(?:when|why)(?:'s| $verb)\\b|"
            "^(?:what|where|who|how|which)(?:'s| (?:\\w+ ){0,2}?$verb)\\b|"
            r'^(?:do i|did i|am i|is there|are there|show me|tell me(?! to\b))\b|\?$')
        .hasMatch(text)) {
      return const Understanding(NotAnAction(), isSure: false);
    }

    final note = caseless(r'^(?:just )?(?:note(?: down)?(?: to self)?|'
                r'take a note|(?:add|make|write)(?: down)?(?: an?)? note)'
                r'(?: that| about| to|:)*\s+(.+)$')
            .firstMatch(text) ??
        caseless(r'^remember that (.+)$').firstMatch(text);
    if (note != null) {
      // "Make a note to call the bank at 5" wants to be reminded.
      final isTodo = !caseless(r'\bnote(?: down)? (?:that|about)\b|note:')
          .hasMatch(text.substring(0, text.length - note[1]!.length));
      if (isTodo) {
        final task = _Parser(note[1]!, original, now, workspaces);
        final understood = task._taskEventOrAlarm();
        if (understood.action case CreateItem(:final draft)
            when draft.time != null) {
          return Understanding(understood.action,
              isSure: false,
              notice: 'This has a time, and a note does not remind. '
                  'So it became ${switch (draft.type) {
                ItemType.alarm => 'an alarm',
                ItemType.event => 'an event',
                _ => 'a task',
              }}.');
        }
      }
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
    // "Add a task for Monday": the day belongs to the task, not to a name as in
    // "the slides for Monday".
    final spoken = SpokenTime(
        text
            .replaceFirstMapped(_requestForDay, (m) => '${m[1]} on ')
            .replaceFirst(caseless(r'\bon (?=today|tomorrow)'), ''),
        now: now);
    final isTimer = spoken.readTimer();
    // Alarms and items that exist already. AURA can only add new ones.
    final isAboutOld = caseless(
            r"\b(?:don'?t|do not|never|no need to) (?:wake|ring|remind)\b|"
            r'^(?:turn (?:off|on)|switch (?:off|on)|enable|stop|disable|skip|change|move|'
            r'postpone|reschedule|shift|snooze|push|delay) (?:my |the |that )?'
            r'(?:\w+ ){0,3}?'
            r'(?:alarm|reminder|meeting|appointment|class|event|task)s?\b')
        .hasMatch(text);
    final isAlarm =
        spoken.isAlarm = isTimer || !isAboutOld && spoken.readAlarm();
    final isUrgent = spoken.take(r'^urgent\b[:, ]*|[, ]*\burgent(?:ly)?\b') ||
        caseless(r'\bimportant\b').hasMatch(text);
    final lead = spoken.readLead();
    if (!isTimer) spoken.readAll();

    var time = spoken.time;
    var title = _title(spoken.leftover);
    // "Add an event called Launch" says what it is, and what its name is.
    final asked = _request.firstMatch(text)?[1]?.toLowerCase();
    if (isAlarm || asked != null) {
      title = _capital(title.replaceFirst(_naming, ''));
    }
    final isEvent = !isAlarm &&
        (asked == 'event' ||
            (asked == null || asked == 'reminder') &&
                time != null &&
                (spoken.end != null || caseless('^$_event').hasMatch(title)));
    var end = isAlarm ? null : spoken.end;
    if (isEvent && time != null && end == null && !spoken.allDay) {
      final length = spoken.readLength();
      if (length != null) {
        end = time.add(length);
        title = _title(spoken.leftover);
      }
    }
    if (isEvent) {
      title = _capital(title.replaceFirst(caseless('^(?:an?|the) '), ''));
    }
    // "6 and 7": only another time is left.
    if (isAlarm &&
        caseless(r'^(?:and|or|[\d\s:.,]|[ap]\.?m)*$').hasMatch(title)) {
      title = isTimer ? 'Timer' : 'Alarm';
    }
    // "Tomorrow at 5", or "is a holiday" from "tomorrow is a holiday".
    final hasNoName = title.isEmpty || caseless('^(?:is|are) ').hasMatch(title);
    if (hasNoName) title = _capital(text);

    // An alarm needs a time that was said, not one that was assumed.
    final hasNoTime = isAlarm && !spoken.hasClock;
    if (hasNoTime) time = null;
    final wantsReminder = asksForReminder(text);
    // A day without a time reminds in the morning, and that is over.
    final isTooLate = wantsReminder &&
        time != null &&
        spoken.allDay &&
        spoken.recurrence == null &&
        isTooLateToRemind(time, now);
    final isOpenQuestion =
        time == null && (isAlarm || isEvent || wantsReminder) ||
            isTooLate ||
            // Half an hour before what?
            lead != null && isLeadInDay(lead) && spoken.allDay;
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
          allDay: spoken.allDay && !hasNoTime,
          recurrence: hasNoTime ? null : spoken.recurrence,
          priority: isUrgent ? ItemPriority.high : ItemPriority.medium,
          reminders: lead == null || time == null ? null : {lead},
          transcript: original,
        ),
        workspaceName: _workspace(),
      ),
      isSure: !hasNoName &&
          !isOpenQuestion &&
          !isAboutOld &&
          !spoken.isSeveral &&
          !spoken.mayBeAlarm &&
          !spoken.isUnclear,
      notice: spoken.isSeveral
          ? 'AURA sets one alarm at a time. This is the first one.'
          : isTooLate
              ? noReminderToday
              : null,
    );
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

  static final _opening = caseless(r'^(?:can you |could you )*'
      r'(?:remind me(?: please)?(?: to| about| that)?|'
      r'(?:notify|alert) me(?: to| about| that)?|tell me to|'
      r"(?:(?:i|we) )?(?:need|have|want) to|i must|i'?ve (?:got )?to|don'?t forget to|"
      r'remember to|'
      '$_add(?: an?| the)?(?: new)? '
      r'(?:task|reminder|event|to-?do)(?: to| for| about|:)?)\b[:, ]*');

  static final _request = caseless('^$_add(?: an?| the)?(?: new)? '
      r'(task|reminder|event|to-?do)\b');

  static final _requestForDay = caseless('(${_request.pattern}) for '
      '(?=(?:today|tomorrow|(?:this |next )?'
      '(?:mon|tues|wednes|thurs|fri|satur|sun)day)\\b)');

  static final _naming = caseless(r'^(?:called|named|titled|labell?ed|'
      r'with (?:the |an? )?(?:name|title|label))(?: of)?\b[:, ]*(?=\S)');

  /// "Schedule a meeting" adds the meeting. "Book" is something to do.
  static final _scheduling = caseless('^(?:schedule|set up|add|create|'
      "i have|there is|there's) (?=$_event)");

  static String _title(String text) {
    // A small word that led to what was taken out goes with it.
    final joint =
        caseless('\\b(?:by|for|from|until|till|before|of|due|starting|is|'
            '(?<!\\b(?:have|need|want|got) )to|'
            'and|,)\\s*(?=$gap)');
    var title =
        text.replaceAll(caseless(r'\s+'), ' ').trim().replaceFirstMapped(
            caseless(r'^(?:add|put) (.+) (?:to|on) my '
                r'(?:to-?do |task |shopping )?(?:list|tasks)$'),
            (m) => m[1]!);
    for (var before = ''; before != title;) {
      before = title;
      title = title
          .replaceAll(joint, '')
          .replaceAll(caseless('$gap\\s*(?=$gap)'), '')
          .replaceFirst(
              caseless('^[\\s$gap,.;:-]+(?:(?:and|to|for|at|about|that)\\b)?'),
              '')
          .replaceFirst(caseless('^(?:to|and) (?=\\w)'), '')
          .replaceFirst(_opening, '')
          .replaceFirst(_scheduling, '')
          .trim();
    }
    title = title
        .replaceAll(gap, ' ')
        .replaceAll(caseless(r'\s+'), ' ')
        .replaceAll(caseless(r'\s+(?=[,.;:])'), '')
        .replaceAll(caseless(r'[\s,;:.-]+$'), '')
        .trim();
    return _capital(title);
  }

  static String _capital(String text) =>
      text.isEmpty ? '' : text[0].toUpperCase() + text.substring(1);
}
