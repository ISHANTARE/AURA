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
    _Parser(text.trim().replaceAll('’', "'"), text.trim(), now, workspaces)
        .parse();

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
    if (text.length > 400) return _note(text, isSure: false);

    final workspace = caseless(r'^(?:please )?(?:create|add|make|new)(?: an?)?'
            r'(?: new)? workspace(?: named| called| for)? (.+)$')
        .firstMatch(text);
    if (workspace != null) {
      return Understanding(CreateWorkspace(_title(workspace[1]!)),
          isSure: true);
    }

    final deletion =
        caseless(r'^(?:please )?(?:delete|remove|cancel)(?: the| my)?'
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
            r'^(?:do i|did i|am i|is there|are there|show me|tell me)\b|\?$')
        .hasMatch(text)) {
      return const Understanding(NotAnAction(), isSure: false);
    }

    final note = caseless(r'^(?:just |please )?(?:note(?: down)?(?: to self)?|'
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
    final spoken = SpokenTime(text, now: now);
    final isTimer = spoken.readTimer();
    // Alarms and items that exist already. AURA can only add new ones.
    final isAboutOld = caseless(
            r"\b(?:don'?t|do not|never|no need to) (?:wake|ring|remind)\b|"
            r'^(?:please )?(?:turn off|switch off|stop|disable|skip|change|move|'
            r'postpone|reschedule|shift|snooze|push|delay) (?:my |the |that )?'
            r'(?:\w+ ){0,3}?'
            r'(?:alarm|reminder|meeting|appointment|class|event|task)s?\b')
        .hasMatch(text);
    const set = r'\b(?:please )?(?:set|add|create|put|keep|need|want)(?: me)?';
    final isSeveral = !isAboutOld &&
        spoken.take('$set(?: my| \\d| two| three| four| five| some| a few)?'
            r'(?: new)? alarms\b');
    final isAlarm = spoken.isAlarm = isTimer ||
        isSeveral ||
        !isAboutOld &&
            spoken.take('$set(?: an?| the| my)?(?: new)? alarm\\b|'
                r'\bwake me(?: up)?\b|'
                r'\b(?:wake|get) up\b(?= (?:at|by|early|before|around|on|every|'
                r'tomorrow)\b)|'
                r'^(?:an? |my |the )?alarm\b(?! clock)');
    final isUrgent = spoken.take(r'^urgent\b[:, ]*|[, ]*\burgent(?:ly)?\b') ||
        caseless(r'\bimportant\b').hasMatch(text);
    final lead = spoken.readLead();
    if (!isTimer) spoken.readAll();

    var time = spoken.time;
    var title = _title(spoken.leftover);
    final isEvent = !isAlarm &&
        time != null &&
        (spoken.end != null || caseless('^$_event').hasMatch(title));
    var end = isAlarm ? null : spoken.end;
    if (isEvent && end == null && !spoken.allDay) {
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
    final wantsReminder = caseless(r'\bremind\b').hasMatch(text);
    // A day without a time reminds in the morning, and that is over.
    final isTooLate = wantsReminder &&
        time != null &&
        spoken.allDay &&
        spoken.recurrence == null &&
        isTooLateToRemind(time, now);
    final isOpenQuestion =
        time == null && (isAlarm || wantsReminder) || isTooLate;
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
          !isSeveral &&
          !spoken.isUnclear,
      notice: isSeveral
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

  static final _opening = caseless(r'^(?:(?:hey |hi |ok(?:ay)? )?aura\b[, ]*)?'
      r'(?:please |can you |could you )*'
      r'(?:remind me(?: to| about| that)?|'
      r"(?:(?:i|we) )?(?:need|have|want) to|i must|i'?ve (?:got )?to|don'?t forget to|"
      r'remember to|'
      r'(?:add|create|make|new|set)(?: an?| the)?(?: new)? '
      r'(?:task|reminder|event|to-?do)(?: to| for| about|:)?)\b[:, ]*');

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
            caseless(r'^(?:please )?(?:add|put) (.+) (?:to|on) my '
                r'(?:to-?do |task |shopping )?(?:list|tasks)$'),
            (m) => m[1]!);
    for (var before = ''; before != title;) {
      before = title;
      title = title
          .replaceAll(joint, '')
          .replaceAll(caseless('$gap\\s*(?=$gap)'), '')
          .replaceFirst(
              caseless('^[\\s$gap,.;:-]+(?:(?:and|to|for|at)\\b)?'), '')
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
