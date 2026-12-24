import 'package:aura/features/capture/domain/capture_action.dart';
import 'package:aura/features/capture/domain/local_parser.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  /// Thursday, noon.
  final now = DateTime(2026, 12, 24, 12);

  Understanding read(String text) =>
      parseLocally(text, now: now, workspaces: const ['College', 'IT']);
  ItemDraft item(String text) => (read(text).action as CreateItem).draft;

  void expectTime(Map<String, DateTime> cases) {
    cases.forEach((text, time) {
      final draft = item(text);
      expect(draft.time, time, reason: text);
      expect(draft.allDay, isFalse, reason: text);
    });
  }

  test('finds the time in everyday sentences', () {
    expectTime({
      'Remind me to call mom at 5': DateTime(2026, 12, 24, 17),
      'call mom at 5 pm': DateTime(2026, 12, 24, 17),
      'call mom at 5:30pm tomorrow': DateTime(2026, 12, 25, 17, 30),
      'Tomorrow at 9 submit the form': DateTime(2026, 12, 25, 9),
      'submit the form tomorrow at 17:45': DateTime(2026, 12, 25, 17, 45),
      'call Priya on Monday at 10 a.m.': DateTime(2026, 12, 28, 10),
      'pay rent on 1 January at 8 am': DateTime(2027, 1, 1, 8),
      'pay rent on Jan 1st at 8 am': DateTime(2027, 1, 1, 8),
      'check the oven in 20 minutes': DateTime(2026, 12, 24, 12, 20),
      'check the oven in half an hour': DateTime(2026, 12, 24, 12, 30),
      'stretch in an hour': DateTime(2026, 12, 24, 13),
      'lunch tomorrow at noon': DateTime(2026, 12, 25, 12),
      'read tonight': DateTime(2026, 12, 24, 20),
      'gym tomorrow morning': DateTime(2026, 12, 25, 9),
      'call at 8 in the evening': DateTime(2026, 12, 24, 20),
      'day after tomorrow at 7 pm dinner': DateTime(2026, 12, 26, 19),
    });
  });

  test('a time that has passed today means the next one', () {
    expect(item('call mom at 9 am').time, DateTime(2026, 12, 25, 9));
    expect(item('call mom at 11').time, DateTime(2026, 12, 24, 23));
  });

  test('a day without a time stays without a time', () {
    for (final (text, day) in [
      ('submit the form tomorrow', DateTime(2026, 12, 25)),
      ('submit the form on friday', DateTime(2026, 12, 25)),
      ('submit the form next Thursday', DateTime(2026, 12, 31)),
      ('submit the form in 3 days', DateTime(2026, 12, 27)),
    ]) {
      final draft = item(text);
      expect(dayOf(draft.time!), day, reason: text);
      expect(draft.allDay, isTrue, reason: text);
      expect(draft.title, 'Submit the form', reason: text);
    }
  });

  test('no date means no date', () {
    final understood = read('Buy milk');
    final draft = item('Buy milk');

    expect(draft.time, isNull);
    expect(draft.title, 'Buy milk');
    expect(understood.isSure, isTrue);
  });

  test('numbers and words that are not a time are left alone', () {
    for (final text in [
      'Buy 5 apples',
      'Read chapter 12',
      'Call the second candidate',
      'Mail Mr. March',
    ]) {
      expect(item(text).time, isNull, reason: text);
      expect(item(text).title, text);
    }
  });

  test('keeps only the title', () {
    expect(item('Remind me to call mom at 5 pm').title, 'Call mom');
    expect(item('add a task to buy milk tomorrow').title, 'Buy milk');
    expect(item('tomorrow at 9 submit the form').title, 'Submit the form');
    expect(item('I need to pay the rent on 1 January').title, 'Pay the rent');
  });

  test('sets alarms for the next such moment', () {
    for (final (text, time) in [
      ('wake me up at 7 am', DateTime(2026, 12, 25, 7)),
      ('wake me up at 7', DateTime(2026, 12, 25, 7)),
      ('set an alarm for 6:30 tomorrow', DateTime(2026, 12, 25, 6, 30)),
      ('alarm in 10 minutes', DateTime(2026, 12, 24, 12, 10)),
      ('set alarm for 13:45', DateTime(2026, 12, 24, 13, 45)),
    ]) {
      final draft = item(text);
      expect(draft.type, ItemType.alarm, reason: text);
      expect(draft.time, time, reason: text);
      expect(draft.recurrence, isNull, reason: text);
    }
  });

  test('an alarm without a time is not guessed', () {
    final understood = read('set an alarm');

    expect(understood.isSure, isFalse);
    expect((understood.action as CreateItem).draft.time, isNull);
  });

  test('understands repetition', () {
    for (final (text, rule) in [
      ('take vitamins every day at 8 am', Recurrence.daily),
      ('gym every monday and thursday at 6 pm', Recurrence.weekly([1, 4])),
      ('alarm at 7 am on weekdays', Recurrence.weekly([1, 2, 3, 4, 5])),
      ('call home every sunday', Recurrence.weekly([7])),
      ('pay rent every month on the 1st', Recurrence.monthly(1)),
    ]) {
      expect(item(text).recurrence, rule, reason: text);
    }
    expect(item('take vitamins every day at 8 am').title, 'Take vitamins');
    expect(item('take vitamins every day at 8 am').time,
        DateTime(2026, 12, 25, 8));
  });

  test('tells notes, workspaces and deletions apart', () {
    final note = item('Note down that the portal opens on Friday');
    expect(note.type, ItemType.note);
    expect(note.title, 'The portal opens on Friday');
    expect(note.time, isNull);

    final workspace = read('create a workspace called IIT Prep').action;
    expect((workspace as CreateWorkspace).name, 'IIT Prep');

    final task = read('delete the task buy milk');
    expect((task.action as DeleteByName).name, 'buy milk');
    expect((task.action as DeleteByName).kind, DeleteKind.item);
    expect(task.isSure, isFalse);

    final whole = read('Delete workspace College').action as DeleteByName;
    expect(whole.kind, DeleteKind.workspace);
    expect(whole.name, 'College');
  });

  test('a question is not saved as a task', () {
    for (final text in [
      'What do I have tomorrow?',
      'when is my exam',
      'how many tasks are open'
    ]) {
      expect(read(text).action, isA<NotAnAction>(), reason: text);
    }
  });

  test('matches a workspace only by whole words', () {
    String? workspace(String text) =>
        (read(text).action as CreateItem).workspaceName;

    expect(workspace('submit the form for college'), 'College');
    expect(workspace('buy fitness bands'), isNull);
    expect(workspace('do it now'), isNull, reason: 'IT is a common word');
  });

  test('marks what is urgent', () {
    expect(item('urgent: call the bank').priority, ItemPriority.high);
    expect(item('call the bank').priority, ItemPriority.medium);
  });

  test('keeps the words of the user', () {
    expect(item('call mom at 5 pm').transcript, 'call mom at 5 pm');
  });

  group('found in review:', () {
    Understanding readAt(DateTime at, String text) =>
        parseLocally(text, now: at);

    /// What a sentence becomes, in short: title | time | repetition | sure.
    String short(String text, {DateTime? at}) {
      final understood = at == null ? read(text) : readAt(at, text);
      final draft = (understood.action as CreateItem).draft;
      String two(int n) => '$n'.padLeft(2, '0');
      String clock(DateTime t) => '${two(t.hour)}:${two(t.minute)}';
      final time = draft.time;
      return [
        if (draft.type != ItemType.task) '${draft.type.name}: ',
        draft.title,
        if (time != null) ' | ${time.day}.${time.month}.',
        if (time != null && !draft.allDay) ' ${clock(time)}',
        if (draft.end != null) '-${clock(draft.end!)}',
        if (draft.recurrence != null) ' | ${draft.recurrence!.toRule()}',
        if (draft.reminders != null) ' | ${draft.reminders}',
        if (!understood.isSure) ' ?',
      ].join();
    }

    void expectAll(Map<String, String> cases, {DateTime? at}) {
      final wrong = [
        for (final MapEntry(key: text, value: wanted) in cases.entries)
          if (short(text, at: at) case final got when got != wanted)
            '$text\n    wanted $wanted\n    got    $got',
      ];
      expect(wrong, isEmpty, reason: wrong.join('\n'));
    }

    test('repetition', () {
      expectAll({
        'pay rent on the 1st of every month': 'Pay rent | 1.1. | MONTHLY:1',
        'pay rent every month on the 1st at 9 am':
            'Pay rent | 1.1. 09:00 | MONTHLY:1',
        'pay rent on the last day of every month':
            'Pay rent | 31.12. | MONTHLY:31',
        'pay rent every month': 'Pay rent | 24.12. | MONTHLY:24 ?',
        'take medicine every morning': 'Take medicine | 25.12. 09:00 | daily',
        'take medicine every night at 10':
            'Take medicine | 24.12. 22:00 | daily',
        'walk the dog every evening at 6:30':
            'Walk the dog | 24.12. 18:30 | daily',
        'gym every Monday to Friday at 6':
            'Gym | 24.12. 18:00 | DAYS:1,2,3,4,5',
        'gym monday to friday at 7 am': 'Gym | 25.12. 07:00 | DAYS:1,2,3,4,5',
        'call mum on Mondays': 'Call mum | 28.12. | DAYS:1',
        'team sync every week on Tuesday at 11':
            'Team sync | 29.12. 11:00 | DAYS:2',
        'gym on mon, wed and fri at 7 am': 'Gym | 25.12. 07:00 | DAYS:1,3,5',
        'gym on weekends at 8 am': 'Gym | 26.12. 08:00 | DAYS:6,7',
        'water plants every alternate day':
            'Water plants every alternate day ?',
        'clean the filter every 2 weeks': 'Clean the filter every 2 weeks ?',
        'renew insurance every year': 'Renew insurance every year ?',
      });
    });

    test('words that only look like a time stay in the title', () {
      expectAll({
        'buy night cream': 'Buy night cream',
        'plan the evening party': 'Plan the evening party',
        'watch the morning show': 'Watch the morning show',
        'remind me to log in at 5': 'Log in | 24.12. 17:00',
        'turn the heater on at 5': 'Turn the heater on | 24.12. 17:00',
        'find out what this is for': 'Find out what this is for',
        'test the fire alarm on Friday': 'Test the fire alarm | 25.12.',
        'buy an alarm clock': 'Buy an alarm clock',
        'buy 3 to 4 apples': 'Buy 3 to 4 apples',
        'move to the 5th floor': 'Move to the 5th floor',
        'support 24/7 customers': 'Support 24/7 customers',
        'add 1/2 cup of sugar to the list': 'Add 1/2 cup of sugar to the list',
        "prepare for tomorrow's exam": "Prepare for tomorrow's exam ?",
        "finish Friday's homework": "Finish Friday's homework ?",
        'look at 5 houses': 'Look houses | 24.12. 17:00 ?',
      });
    });

    test('days', () {
      expectAll({
        'call Raj in 3 days at 10 am': 'Call Raj | 27.12. 10:00',
        'submit in 2 weeks': 'Submit | 7.1.',
        'renew the pass in 2 months': 'Renew the pass | 24.2.',
        'submit report Friday 5pm': 'Submit report | 25.12. 17:00',
        'submit report by Friday': 'Submit report | 25.12.',
        'Friday submit report': 'Submit report | 25.12.',
        'dentist next Tuesday at 4 pm': 'Dentist | 29.12. 16:00 ?',
        'pay the bill on the 5th': 'Pay the bill | 5.1.',
        'pay the bill on the 5th at 6 pm': 'Pay the bill | 5.1. 18:00',
        'submit on 31 April': 'Submit on 31 April ?',
        'submit on 5 January 2027': 'Submit | 5.1.',
        'trip on 25/12/2026': 'Trip | 25.12.',
        'finish it next week': 'Finish it | 31.12. ?',
        'finish it next month': 'Finish it next month ?',
        'remind me tomorrow to call mom': 'Call mom | 25.12.',
        'tomorrow remind me to call mom at 5': 'Call mom | 25.12. 17:00',
      });
      final leap = item('party on 29 February').time!;
      expect((leap.year, leap.month, leap.day), (2028, 2, 29));
    });

    test('times', () {
      expectAll({
        'call at 515 pm': 'Call | 24.12. 17:15',
        'call at 5 30 pm': 'Call | 24.12. 17:30',
        'call mum at half past 6': 'Call mum | 24.12. 18:30',
        'call mum at quarter to 7 pm': 'Call mum | 24.12. 18:45',
        'call mum at quarter past seven': 'Call mum | 24.12. 19:15',
        'call mum at five': 'Call mum | 24.12. 17:00',
        'call mum at five thirty pm': 'Call mum | 24.12. 17:30',
        "call mum at 6 o'clock": 'Call mum | 24.12. 18:00',
        'call mum tomorrow evening at 7': 'Call mum | 25.12. 19:00',
        'call mum tomorrow morning 7': 'Call mum | 25.12. 07:00',
        'call mum at 7 in the morning': 'Call mum | 25.12. 07:00',
        'call mum at 2 at night': 'Call mum | 25.12. 02:00',
        'take it at 12 at night': 'Take it | 25.12. 00:00',
        'take it tonight at 12': 'Take it | 25.12. 00:00',
        'take it at 12 midnight': 'Take it | 25.12. 00:00',
        'lunch tomorrow at 12 noon': 'Lunch | 25.12. 12:00',
        'check it in an hour and a half': 'Check it | 24.12. 13:30',
        'check it in 2 hours and 15 minutes': 'Check it | 24.12. 14:15',
        'submit before 5 pm': 'Submit | 24.12. 17:00',
        'call at 5 tomorrow and ask about the fee':
            'Call and ask about the fee | 25.12. 17:00',
      });
    });

    test('in the evening, "today at 8" is still ahead', () {
      expectAll({
        'pay the bill today at 8': 'Pay the bill | 24.12. 20:00',
        'pay the bill today at 8 am': 'Pay the bill | 24.12. 08:00 ?',
        'pay the bill at 9': 'Pay the bill | 24.12. 21:00',
        'pay the bill today at 6': 'Pay the bill | 24.12. 18:00 ?',
      }, at: DateTime(2026, 12, 24, 19));
    });

    test('events and how long they take', () {
      expectAll({
        'meeting with Priya on friday from 3 to 4 pm':
            'event: Meeting with Priya | 25.12. 15:00-16:00',
        'meeting tomorrow 10:30 to 11:30':
            'event: Meeting | 25.12. 10:30-11:30',
        'team meeting tomorrow from 11 to 1 pm':
            'event: Team meeting | 25.12. 11:00-13:00',
        'study maths from 6 pm to 8 pm':
            'event: Study maths | 24.12. 18:00-20:00',
        'schedule a meeting with Priya tomorrow at 5':
            'event: Meeting with Priya | 25.12. 17:00',
        'I have a dentist appointment on 5 January at 11 am':
            'event: Dentist appointment | 5.1. 11:00',
        'maths exam on Monday': 'event: Maths exam | 28.12.',
        'prepare for the exam on Monday': 'Prepare for the exam | 28.12.',
        'meeting tomorrow at 5 pm for 2 hours':
            'event: Meeting | 25.12. 17:00-19:00',
        'meeting at 5 pm remind me 30 minutes before':
            'event: Meeting | 24.12. 17:00 | {30}',
        'remind me 1 day before the exam on 5 January at 9 am':
            'event: Exam | 5.1. 09:00 | {1440}',
      });
    });

    test('alarms', () {
      expectAll({
        'wake me up tomorrow morning': 'alarm: Alarm ?',
        'wake me up at 5 every day': 'alarm: Alarm | 25.12. 05:00 | daily',
        'wake me up at 6 for the train': 'alarm: The train | 25.12. 06:00',
        'alarm 7 am weekdays': 'alarm: Alarm | 25.12. 07:00 | DAYS:1,2,3,4,5',
      });
    });

    test('deletions that may be tasks', () {
      final task = read('cancel Netflix subscription on Friday');
      final action = task.action as DeleteByName;
      expect(action.name, 'Netflix subscription on Friday');
      final otherwise = action.otherwise!;
      expect((otherwise.action as CreateItem).draft.title,
          'Cancel Netflix subscription');
      expect(otherwise.isSure, isTrue);

      final clear = read('delete the task buy milk').action as DeleteByName;
      expect(clear.otherwise, isNull, reason: 'it names a task');
    });

    test('notes', () {
      final page = read('Today we spoke about the plan. ' * 20);
      expect((page.action as CreateItem).draft.type, ItemType.note);
      expect(page.isSure, isFalse);

      expect(item('remember that the wifi password is sunset').type,
          ItemType.note);
      final long = item('note that ${'😀' * 80}');
      expect(long.title.runes.length, lessThan(70));
      expect(long.title.runes.where((r) => r >= 0xD800 && r < 0xE000), isEmpty);
    });

    test('is quick with any text', () {
      final watch = Stopwatch()..start();
      for (final part in ['at 5 ', 'every ', 'on monday ', '1', 'in a ']) {
        read(part * 2000);
        read(part * (390 ~/ part.length));
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 3)));
    });
  });
}
