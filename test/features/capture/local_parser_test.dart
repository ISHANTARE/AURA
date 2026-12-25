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

  test('a name that is given is the title', () {
    for (final (text, title) in [
      ('set an alarm in 2 minutes called Gym time', 'Gym time'),
      ('set an alarm for 7 am named gym', 'Gym'),
      ('alarm at 7 am with the label gym', 'Gym'),
      ('set a timer for 5 minutes called pasta', 'Pasta'),
      ('create an event called Party on Friday at 8 pm', 'Party'),
      ('add an event on Friday at 8 pm called Party', 'Party'),
      ('add a task called Buy paint', 'Buy paint'),
      ('add a task for tomorrow titled Buy paint', 'Buy paint'),
      ('add a task for Monday buy paint', 'Buy paint'),
      ('set a reminder for 5 pm called Buy paint', 'Buy paint'),
      ('called mom about the trip', 'Called mom about the trip'),
    ]) {
      expect(item(text).title, title, reason: text);
      expect(read(text).isSure, isTrue, reason: text);
    }
  });

  test('"event" and "task" are taken at their word', () {
    for (final (text, type) in [
      ('create an event called Launch on Friday at 8 pm', ItemType.event),
      ('add an event for the launch on Friday at 8 pm', ItemType.event),
      ('new event tomorrow launch day', ItemType.event),
      ('schedule an event on Friday at 8 pm called Launch', ItemType.event),
      ('add a task called Party shopping for tomorrow', ItemType.task),
      ('add a task for Friday at 8 pm: meeting notes', ItemType.task),
      ('plan the event on Friday', ItemType.task),
    ]) {
      expect(item(text).type, type, reason: text);
      expect(read(text).isSure, isTrue, reason: text);
    }
    expect(item('add an event called Launch').type, ItemType.event);
    expect(read('add an event called Launch').isSure, isFalse,
        reason: 'it needs a day');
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
            'Gym | 24.12. 18:00 | DAYS:1,2,3,4,5 ?',
        'gym every Monday to Friday at 6 pm':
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
        'look at 5 houses': 'Look at 5 houses ?',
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

    test('numbers that are no time', () {
      expectAll({
        'take 2 tablets every morning': 'Take 2 tablets | 25.12. 09:00 | daily',
        'take 2 tablets every night': 'Take 2 tablets | 24.12. 20:00 | daily',
        'remind me to take 2 tablets at 8 in the morning':
            'Take 2 tablets | 25.12. 08:00',
        'take 1 tablet at night': 'Take 1 tablet | 24.12. 20:00',
        'buy 2 kg rice tomorrow evening': 'Buy 2 kg rice | 25.12. 18:00',
        'call 3 people tonight': 'Call 3 people | 24.12. 20:00',
        'read 10 pages tonight': 'Read 10 pages | 24.12. 20:00',
        'read chapter 12 tomorrow': 'Read chapter 12 | 25.12.',
        'read chapters 3 to 5 tomorrow': 'Read chapters 3 to 5 | 25.12.',
        'meeting in room 5 tomorrow morning':
            'event: Meeting in room 5 | 25.12. 09:00',
        'class 10 exam on Monday morning':
            'event: Class 10 exam | 28.12. 09:00',
        'book a table for 4 at 8 pm': 'Book a table for 4 | 24.12. 20:00',
        'meet Raj at 5 star hotel tomorrow':
            'Meet Raj at 5 star hotel | 25.12.',
        'pay 500 to the plumber tomorrow': 'Pay 500 to the plumber | 25.12.',
        'check the files one by one': 'Check the files one by one',
        'buy a hat for the sun': 'Buy a hat for the sun',
      });
    });

    test('more ways to say a day', () {
      expectAll({
        'party on 31st at 9 pm': 'event: Party | 31.12. 21:00',
        'exam on 10th at 10 am': 'event: Exam | 10.1. 10:00',
        'pay electricity bill by 10th': 'Pay electricity bill | 10.1.',
        'pay electricity bill before the 10th': 'Pay electricity bill | 10.1.',
        'exam on 15/1 at 10 am': 'event: Exam | 15.1. 10:00',
        'exam on 15/01/27 at 10 am': 'event: Exam | 15.1. 10:00',
        'exam on 5/1 at 10 am': 'event: Exam | 5.1. 10:00 ?',
        'call mom day after at 5 pm': 'Call mom | 26.12. 17:00 ?',
        'meeting day after tomorrow morning 10:30':
            'event: Meeting | 26.12. 10:30',
        'call mom tmrw at 5 pm': 'Call mom | 25.12. 17:00',
        'call mom tommorow at 5 pm': 'Call mom | 25.12. 17:00',
        'call mom tommorrow at 5 pm': 'Call mom | 25.12. 17:00',
        'pay rent every 15th': 'Pay rent | 15.1. | MONTHLY:15',
        'pay rent every 1st of the month': 'Pay rent | 1.1. | MONTHLY:1',
        'pay rent on 5th of every month': 'Pay rent | 5.1. | MONTHLY:5',
        'team call every monday morning': 'Team call | 28.12. 09:00 | DAYS:1',
        'yoga every saturday and sunday morning':
            'Yoga | 26.12. 09:00 | DAYS:6,7',
        'walk every day morning': 'Walk | 25.12. 09:00 | daily',
        'exam on 5 january morning': 'event: Exam | 5.1. 09:00',
        'submit the weekly report on Friday':
            'Submit the weekly report | 25.12.',
        'submit assignment on 3rd January 5:30pm':
            'Submit assignment | 3.1. 17:30',
      });
    });

    test('more ways to say a time', () {
      expectAll({
        'call mom at 530': 'Call mom | 24.12. 17:30',
        'call mom at 5 30': 'Call mom | 24.12. 17:30',
        'call mom at 5.30': 'Call mom | 24.12. 17:30',
        'call at 7 in morning': 'Call | 25.12. 07:00',
        'call at 11 in night tomorrow': 'Call | 25.12. 23:00',
        'call dad 2 hours from now': 'Call dad | 24.12. 14:00',
        'submit report within 2 hours': 'Submit report | 24.12. 14:00',
        'submit form before 5': 'Submit form | 24.12. 17:00',
        'call mom after 5': 'Call mom | 24.12. 17:00',
        'call mom by five': 'Call mom | 24.12. 17:00',
        'call mom at five o clock': 'Call mom | 24.12. 17:00',
        'tomorrow evening 5 o clock call mom': 'Call mom | 25.12. 17:00',
        'dinner tomorrow at 8': 'Dinner | 25.12. 20:00',
        'party on saturday at 8': 'event: Party | 26.12. 20:00',
        'movie on friday at 9:30': 'Movie | 25.12. 21:30',
        'breakfast with Asha tomorrow at 8':
            'Breakfast with Asha | 25.12. 08:00',
        'fix the smoke alarm in the kitchen tomorrow at 5':
            'Fix the smoke alarm in the kitchen | 25.12. 17:00',
        'set alarm for 6 30': 'alarm: Alarm | 25.12. 06:30',
        'wake me up at 6 15 tomorrow': 'alarm: Alarm | 25.12. 06:15',
        'wake me up at 5 in evening': 'alarm: Alarm | 24.12. 17:00',
        'set my alarm to 7': 'alarm: Alarm | 25.12. 07:00',
        'keep an alarm for 7 am': 'alarm: Alarm | 25.12. 07:00',
        'set a timer for 10 minutes': 'alarm: Timer | 24.12. 12:10',
      });
    });

    test('asks about everything that could mean something else', () {
      final wrong = [
        for (final text in [
          'take medicine at 8 am and 8 pm',
          'wake me up at 6 am and 7 am',
          'wake me up tomorrow at 6 and 7',
          'remind me to call mom at 5 and dad at 6',
          'call mom at 10 to 5',
          'call mom at 7 tomorrow',
          'gym tomorrow at 6',
          'flight tomorrow at 6:30',
          'take medicine every day at 8',
          'wake me up at 5 45',
          'meeting tomorrow 5',
          'meeting tomorrow 5.30',
          'meeting tomorrow 10 to 11',
          'exam on 10 at 10 am',
          'submit report by EOD',
          'submit report by the end of the day',
          'call mom after lunch',
          'take medicine twice a day',
          'take medicine 3 times a day',
          'pay the fee in January',
          'party every friday night at 12',
          'exam on Monday and Tuesday at 10 am',
          'workshop on saturday and sunday',
          'trip from friday to sunday',
          'I am on leave from monday to friday',
          'go for a daily walk at 6 pm',
          'jog early morning tomorrow',
          'call mom at 5 buy milk',
          'meet at 10 in the afternoon',
        ])
          if (read(text).isSure) '$text\n    got    ${short(text)}',
      ];
      expect(wrong, isEmpty, reason: wrong.join('\n'));
    });

    test('keeps the likely reading of an unsure sentence', () {
      expectAll({
        'meeting tomorrow 5': 'event: Meeting | 25.12. 17:00 ?',
        'meeting tomorrow 5.30': 'event: Meeting | 25.12. 17:30 ?',
        'meeting tomorrow 10 to 11': 'event: Meeting | 25.12. 10:00-11:00 ?',
        'take medicine at 8 am and 8 pm':
            'Take medicine and 8 pm | 25.12. 08:00 ?',
        'exam on Monday and Tuesday at 10 am':
            'event: Exam | 28.12. 10:00 | DAYS:1,2 ?',
      });
    });

    test('small words that belong to a time go with it', () {
      expectAll({
        'book tickets at 8 am sharp tomorrow': 'Book tickets | 25.12. 08:00',
        'electricity bill is due on 15th': 'Electricity bill | 15.1.',
        'project deadline is 5 january': 'Project deadline | 5.1.',
        'sync with the team at 4ish': 'Sync with the team | 24.12. 16:00',
        'add buy eggs to my list': 'Buy eggs',
        'class at 8 tomorrow': 'event: Class | 25.12. 08:00 ?',
        'conference from 10 to 12 january': 'event: Conference | 10.1. ?',
        'trip 10-12 january': 'Trip | 10.1. ?',
        'buy a ticket for the 7 pm show':
            'Buy a ticket for the show | 24.12. 19:00 ?',
        'call mom 7': 'Call mom 7 ?',
        "party on new year's eve": "Party on new year's eve ?",
        'watch Rocky 4': 'Watch Rocky 4',
      });
    });

    test('an alarm said at night is for that night', () {
      expectAll({
        'wake me up at 3': 'alarm: Alarm | 25.12. 03:00',
        'wake me up at 3:30': 'alarm: Alarm | 25.12. 03:30',
        'set alarm for 12:30': 'alarm: Alarm | 25.12. 00:30',
        'wake me up at 6': 'alarm: Alarm | 25.12. 06:00',
      }, at: DateTime(2026, 12, 24, 22, 30));
      expectAll({
        'wake me up at 3': 'alarm: Alarm | 24.12. 15:00',
      });
    });

    test('early in the morning, "at 7" is this morning', () {
      expectAll({
        'call mom at 7': 'Call mom | 24.12. 07:00',
        'call mom at 5 pm': 'Call mom | 24.12. 17:00',
        'call mom at 2': 'Call mom | 24.12. 14:00',
      }, at: DateTime(2026, 12, 24, 5));
    });

    test('in the evening, "today at 8" is still ahead', () {
      expectAll({
        'pay the bill today at 8': 'Pay the bill | 24.12. 20:00',
        'pay the bill today at 8 am': 'Pay the bill | 24.12. 08:00 ?',
        'pay the bill today at 9': 'Pay the bill | 24.12. 21:00',
        'pay the bill today at 6': 'Pay the bill | 24.12. 18:00 ?',
      }, at: DateTime(2026, 12, 24, 19));
    });

    test('during the night, "at night" can be now', () {
      expectAll({
        'take out the trash at night': 'Take out the trash | 25.12. 20:00 ?',
        'take out the trash in the morning':
            'Take out the trash | 25.12. 09:00',
      }, at: DateTime(2026, 12, 24, 21));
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

    test('where a repetition ends is not where it starts', () {
      expectAll({
        'take antibiotics every day at 9 am until 5 January':
            'Take antibiotics until 5 January | 25.12. 09:00 | daily ?',
        'class every Monday until 30 April at 10':
            'event: Class until 30 April | 28.12. 10:00 | DAYS:1 ?',
        'take vitamins every day at 9 am for 5 days':
            'Take vitamins for 5 days | 25.12. 09:00 | daily ?',
        'take vitamins for two weeks every day at 9 am':
            'Take vitamins for two weeks | 25.12. 09:00 | daily ?',
        'take pills every single day at 9 pm':
            'Take pills | 24.12. 21:00 | daily',
        'gym every day starting Monday at 7 am': 'Gym | 28.12. 07:00 | daily',
        'work until 5 pm': 'Work | 24.12. 17:00 ?',
      });
    });

    test('days that are left out', () {
      expectAll({
        'gym every day except Sunday at 7 am':
            'Gym | 25.12. 07:00 | DAYS:1,2,3,4,5,6',
        'wake me up at 6:30 every day except Sunday':
            'alarm: Alarm | 25.12. 06:30 | DAYS:1,2,3,4,5,6',
        'gym every day at 7 am except on weekends':
            'Gym | 25.12. 07:00 | DAYS:1,2,3,4,5',
        'yoga daily at 7 am but not on Fridays':
            'Yoga | 26.12. 07:00 | DAYS:1,2,3,4,6,7',
        'gym on weekdays except Monday and Friday at 7 am':
            'Gym | 29.12. 07:00 | DAYS:2,3,4',
        'send everything except the report on Friday':
            'Send everything except the report | 25.12.',
      });
    });

    test('just after midnight, "tomorrow" may be the coming morning', () {
      expectAll({
        'wake me up tomorrow at 7': 'alarm: Alarm | 25.12. 07:00 ?',
        'wake me up at 7': 'alarm: Alarm | 24.12. 07:00',
        'call mom tonight at 9': 'Call mom | 24.12. 21:00 ?',
      }, at: DateTime(2026, 12, 24, 0, 30));
    });

    test('getting up', () {
      expectAll({
        'I have to wake up at 5 tomorrow': 'alarm: Alarm | 25.12. 05:00',
        'need to wake up at 5 tomorrow': 'alarm: Alarm | 25.12. 05:00',
        'get up at 5 tomorrow': 'alarm: Alarm | 25.12. 05:00',
        'wake up mom at 6 am': 'Wake up mom | 25.12. 06:00',
        "don't wake me up at 6 am": "Don't wake me up | 25.12. 06:00 ?",
        'turn off the alarm at 7 am': 'Turn off the alarm | 25.12. 07:00 ?',
        'move my dentist appointment to 5 pm':
            'Move my dentist appointment | 24.12. 17:00 ?',
        'move the sofa at 5 pm': 'Move the sofa | 24.12. 17:00',
      });
    });

    test('short names of days', () {
      expectAll({
        'dentist mon 10am': 'Dentist | 28.12. 10:00',
        'movie fri 5pm': 'Movie | 25.12. 17:00',
        'dentist tue at 4 pm': 'Dentist | 29.12. 16:00',
        'gym sat': 'Gym | 26.12. ?',
        'study for SAT': 'Study for SAT ?',
        'sit in the sun': 'Sit in the sun',
      });
    });

    test('a word such as "dinner" decides only if it is what happens', () {
      expectAll({
        'dinner with Asha tomorrow at 9': 'Dinner with Asha | 25.12. 21:00',
        'dinner tomorrow at 10': 'Dinner | 25.12. 22:00 ?',
        'buy dinner ingredients at 11 tomorrow':
            'Buy dinner ingredients | 25.12. 11:00 ?',
        'book movie tickets at 10 tomorrow':
            'Book movie tickets | 25.12. 10:00 ?',
        'party planning meeting at 10 tomorrow':
            'event: Party planning meeting | 25.12. 10:00 ?',
        'flight at 5 tomorrow': 'event: Flight | 25.12. 17:00 ?',
      });
      expectAll({
        'exam at 9': 'event: Exam | 24.12. 21:00 ?',
      }, at: DateTime(2026, 12, 24, 20));
    });

    test('timers and spans of time', () {
      expectAll({
        'set a 10 minute timer': 'alarm: Timer | 24.12. 12:10',
        'timer for 5 minutes': 'alarm: Timer | 24.12. 12:05',
        'set a timer for 1 hour 30 minutes': 'alarm: Timer | 24.12. 13:30',
        'start a timer for half an hour': 'alarm: Timer | 24.12. 12:30',
        'call mom in 1.5 hours': 'Call mom | 24.12. 13:30',
        'call mom in 2 and a half hours': 'Call mom | 24.12. 14:30',
        'call mom in forty minutes': 'Call mom | 24.12. 12:40',
        'call mom in twenty five minutes': 'Call mom | 24.12. 12:25',
        'call mom in a couple of hours': 'Call mom in a couple of hours ?',
        'call mom in 10-15 minutes': 'Call mom in 10-15 minutes ?',
        'call mom in a few days': 'Call mom in a few days ?',
        'read for 20 minutes tonight': 'Read for 20 minutes | 24.12. 20:00',
      });
    });

    test('days in words', () {
      expectAll({
        'meeting on the second of April at 4 pm': 'event: Meeting | 2.4. 16:00',
        'party on the twenty first of January at 8 pm':
            'event: Party | 21.1. 20:00',
        'pay rent on the first': 'Pay rent | 1.1.',
        'check if the first may work': 'Check if the first may work',
        'submit form 2027-02-05': 'Submit form | 5.2.',
        'call Bob two weeks from Monday': 'Call Bob | 11.1.',
        'call Bob a week from tomorrow at 5 pm': 'Call Bob | 1.1. 17:00',
        'finish slides the day before Tuesday': 'Finish slides | 28.12.',
        'call mom the day after tomorrow at 5': 'Call mom | 26.12. 17:00',
        'call mom later today': 'Call mom | 24.12.',
        'finish slides 2 days before Tuesday': 'Finish slides | 27.12.',
        'leave at twenty five past six': 'Leave | 24.12. 18:25',
      });
    });

    test('asks if a word about time is left over', () {
      final wrong = [
        for (final text in [
          'call mom christmas eve at 8 pm',
          'party on halloween',
          'send photos from last Sunday',
          'write down what I did yesterday',
          'water the plants every three days at 8 am',
          'water the plants every two days',
          'meeting 2 to 3',
          'office 9 to 6',
          'lunch 12 to 1',
          'call Bob the week after next',
          'take the pills for 5 days at 9 am',
          'call mom 20 minutes before the match',
          'call the landlord mid January',
          'set the kitchen timer',
          'pay the fee before the last week of March',
          'call mom at 5 or 6',
          'call mom between 5 and 6',
          'call mom at 5 pm or 6 pm',
          'call mom not before 5 pm',
          'pills at 8, 12 and 6',
          'leave at 10 to 5 pm',
          'class 9 to 11 tomorrow',
          'meeting 10 to 11 with Raj tomorrow',
          'puja on Dussehra at 10 am',
          'wish Raj on 20 January at midnight',
          'be home by half 7',
          'early tomorrow call the bank',
          'buy a gift for Friday night dinner',
          'print slides for tomorrow meeting',
          'tomorrow is a holiday',
          'tomorrow at 5 pm',
          'tonight',
        ])
          if (read(text).isSure) '$text\n    got    ${short(text)}',
      ];
      expect(wrong, isEmpty, reason: wrong.join('\n'));
    });

    test('nothing that should ring or remind is saved in silence', () {
      expectAll({
        'set two alarms for 6 and 7': 'alarm: Alarm | 25.12. 06:00 ?',
        'set alarms for 6 and 7': 'alarm: Alarm | 25.12. 06:00 ?',
        'make a note to call the bank at 5 pm':
            'Call the bank | 24.12. 17:00 ?',
        'note to self call the bank tomorrow at 10':
            'Call the bank | 25.12. 10:00 ?',
        'remember that I have to pay rent on Friday': 'Pay rent | 25.12. ?',
        'make a note to thank Priya': 'note: Thank Priya',
        'note that the exam is in room 5': 'note: The exam is in room 5',
        'remind me to call Dad today': 'Call Dad | 24.12. ?',
        'call Dad today': 'Call Dad | 24.12.',
      });
      expect(read('remind me to call Dad today').notice, contains('time'));
      expectAll({'remind me to call Dad today': 'Call Dad | 24.12.'},
          at: DateTime(2026, 12, 24, 8));
    });

    test('asks whether the morning or the evening is meant', () {
      expectAll({
        'go to sleep at 11': 'Go to sleep | 24.12. 23:00',
        'go to bed at 10:30': 'Go to bed | 24.12. 22:30',
        'go to bed at 12': 'Go to bed | 24.12. 12:00 ?',
        'call the bank at 9:30': 'Call the bank | 24.12. 21:30 ?',
        'call mom at 11:30': 'Call mom | 24.12. 11:30',
      }, at: DateTime(2026, 12, 24, 10, 30));
      expectAll({
        'remind me at 12 to take my medicine':
            'Take my medicine | 25.12. 12:00 ?',
      }, at: DateTime(2026, 12, 24, 23, 10));
    });

    test('a span that ends after midnight', () {
      expectAll({
        'party on Saturday from 8 pm to 1': 'event: Party | 26.12. 20:00-01:00',
        'night duty tomorrow from 9 pm to 6':
            'event: Night duty | 25.12. 21:00-06:00',
        'party on Saturday from 8 pm to 12':
            'event: Party | 26.12. 20:00-00:00',
        'work tomorrow from 9 am to 5': 'event: Work | 25.12. 09:00-17:00',
      });
    });

    test('no part of a repetition is lost', () {
      final wrong = [
        for (final text in [
          'pay rent on the 1st and 15th of every month',
          'gym every Monday and on Thursday at 6 pm',
          'biweekly sync on Monday at 10 am',
          'bi-weekly sync on Monday at 10 am',
        ])
          if (read(text).isSure) '$text\n    got    ${short(text)}',
      ];
      expect(wrong, isEmpty, reason: wrong.join('\n'));
      expectAll({
        'gym every day starting Monday at 6 pm': 'Gym | 28.12. 18:00 | daily',
      });
    });

    test('names that contain a time are asked about', () {
      final wrong = [
        for (final text in [
          'read The Midnight Library',
          'read Tuesdays with Morrie',
          'buy midnight blue paint',
        ])
          if (read(text).isSure) '$text\n    got    ${short(text)}',
      ];
      expect(wrong, isEmpty, reason: wrong.join('\n'));
      expectAll({
        "submit it in two weeks' time": 'Submit it | 7.1.',
        "check it in an hour's time": 'Check it | 24.12. 13:00',
        'yoga Tuesdays at 6 pm': 'Yoga | 29.12. 18:00 | DAYS:2',
        'call mom tomorrow noon': 'Call mom | 25.12. 12:00',
      });
    });

    test('short ways to write a time', () {
      expectAll({
        'meet Raj weds 3pm': 'Meet Raj | 30.12. 15:00',
        'check the cake in 2h': 'Check the cake | 24.12. 14:00',
        'check the cake in 45m': 'Check the cake | 24.12. 12:45',
        'check the cake in 1h 30m': 'Check the cake | 24.12. 13:30',
        'turn off the gas in 10': 'Turn off the gas in 10 ?',
        'submit the form by December 20': 'Submit the form | 20.12. ?',
        'submit the form by November 5': 'Submit the form | 5.11.',
      });
    });

    test('"when I" begins something to do, "when is" a question', () {
      expect(
          item('when I get home call John').title, 'When I get home call John');
      expect(item('how to fix the tap, ask Raj').type, ItemType.task);
      for (final text in [
        'when is my exam',
        "what's on today",
        'which tasks are due',
        'how many tasks do I have',
        'where did I park',
        'call John?',
      ]) {
        expect(read(text).action, isA<NotAnAction>(), reason: text);
      }
    });

    // For the sentences below: the title, the time, and whether it is sure.
    void expectRead(
        ItemType type, Map<String, (String, DateTime?, bool)> cases) {
      cases.forEach((text, expected) {
        final draft = item(text);
        expect(
          (draft.type, draft.title, draft.time, read(text).isSure),
          (type, expected.$1, expected.$2, expected.$3),
          reason: text,
        );
      });
    }

    test('an alarm is an alarm however it is asked for', () {
      final six = DateTime(2026, 12, 25, 6);
      expectRead(ItemType.alarm, {
        'Create a morning alarm for 7': (
          'Alarm',
          DateTime(2026, 12, 25, 7),
          true
        ),
        'Set another alarm for 7 am': (
          'Alarm',
          DateTime(2026, 12, 25, 7),
          true
        ),
        'Set a gym alarm for 6': ('Gym', six, true),
        'Set an early alarm for 6': ('Alarm', six, true),
        'Set my wake-up alarm for 6': ('Wake-up', six, true),
        'Set up an alarm for 6 am': ('Alarm', six, true),
        'Make an alarm for 6 am': ('Alarm', six, true),
        'Schedule an alarm for 6 am': ('Alarm', six, true),
        'Give me an alarm at 6 am': ('Alarm', six, true),
        'I need an alarm at 6 am': ('Alarm', six, true),
        'Set a 6 am alarm': ('Alarm', six, true),
        'Set a 6:30 a.m. alarm': ('Alarm', DateTime(2026, 12, 25, 6, 30), true),
        '6 am alarm tomorrow': ('Alarm', six, true),
        // Or this afternoon?
        '5:30 alarm': ('Alarm', DateTime(2026, 12, 25, 5, 30), false),
        'Get me up at 6 am': ('Alarm', six, true),
        'New alarm 6 am': ('Alarm', six, true),
        'Wake-up alarm at 6 am': ('Alarm', six, true),
        'Set one more alarm for 6 am': ('Alarm', six, true),
        // How often?
        'Set a recurring alarm for 6 am': ('Recurring', six, false),
        'Please wake me at 6': ('Alarm', six, true),
        'Set a nap alarm for 30 minutes': ('Nap for 30 minutes', null, false),
        'Set a 10 minute alarm': (
          'Timer',
          DateTime(2026, 12, 24, 12, 10),
          true
        ),
      });
      for (final text in [
        'Daily alarm at 5:30',
        'Everyday alarm at 5:30 am',
        '5:30 am alarm every day',
        'Set a daily alarm for 5:30',
      ]) {
        expect(item(text).type, ItemType.alarm, reason: text);
        expect(item(text).time, DateTime(2026, 12, 25, 5, 30), reason: text);
        expect(item(text).recurrence, Recurrence.daily, reason: text);
        expect(read(text).isSure, isTrue, reason: text);
      }
      expect(item('Set a weekday alarm for 6 am').recurrence,
          Recurrence.weekly([1, 2, 3, 4, 5]));
    });

    test('an alarm that is a thing is something to do', () {
      expectRead(ItemType.task, {
        'Set the house alarm at 10 pm': (
          'Set the house alarm',
          DateTime(2026, 12, 24, 22),
          true
        ),
        'Buy an alarm clock': ('Buy an alarm clock', null, true),
        'Fix the car alarm tomorrow': (
          'Fix the car alarm',
          DateTime(2026, 12, 25, 23, 59),
          true
        ),
      });
      // What looks like an alarm but was not understood as one is shown.
      expect(read('Gym alarm at 6 am').isSure, isFalse);
      expect(read('Turn on my alarm for 6').isSure, isFalse);
    });

    test('a range with minutes on one side has both ends', () {
      void range(String text, DateTime start, DateTime end, {bool? isSure}) {
        expect(item(text).time, start, reason: text);
        expect(item(text).end, end, reason: text);
        if (isSure != null) expect(read(text).isSure, isSure, reason: text);
      }

      range('Meeting 10-11:30 tomorrow', DateTime(2026, 12, 25, 10),
          DateTime(2026, 12, 25, 11, 30),
          isSure: true);
      expect(item('Meeting 10-11:30 tomorrow').title, 'Meeting');
      range('Lecture every Monday 9 to 10:30 am', DateTime(2026, 12, 28, 9),
          DateTime(2026, 12, 28, 10, 30),
          isSure: true);
      range('Interview 10 to 11:30 tomorrow', DateTime(2026, 12, 25, 10),
          DateTime(2026, 12, 25, 11, 30));
      range('Interview 3-4:30 on Friday', DateTime(2026, 12, 25, 15),
          DateTime(2026, 12, 25, 16, 30),
          isSure: true);
      range('Workshop 9-12:30 every Saturday', DateTime(2026, 12, 26, 9),
          DateTime(2026, 12, 26, 12, 30),
          isSure: true);
      range('Shift 06:00-14:00 tomorrow', DateTime(2026, 12, 25, 6),
          DateTime(2026, 12, 25, 14),
          isSure: true);
    });

    test('a name can say which half of the day is meant', () {
      expectRead(ItemType.task, {
        'Morning walk at 6': ('Morning walk', DateTime(2026, 12, 25, 6), true),
        'Morning run tomorrow at 5:30': (
          'Morning run',
          DateTime(2026, 12, 25, 5, 30),
          true
        ),
        'Morning prayer at 5 every day': (
          'Morning prayer',
          DateTime(2026, 12, 25, 5),
          true
        ),
        'Night pill at 10 every day': (
          'Night pill',
          DateTime(2026, 12, 24, 22),
          true
        ),
        'Take the night medicine at 9 every day': (
          'Take the night medicine',
          DateTime(2026, 12, 24, 21),
          true
        ),
        'Night shift at 9 tomorrow': (
          'Night shift',
          DateTime(2026, 12, 25, 21),
          true
        ),
      });
      // Here only the report has it in its name.
      expect(read('Print the morning report at 5').isSure, isFalse);
    });

    test('a leading zero is written on a clock with 24 hours', () {
      expectRead(ItemType.task, {
        'Leave at 06:30': ('Leave', DateTime(2026, 12, 25, 6, 30), true),
        'Leave at 05:00 tomorrow': ('Leave', DateTime(2026, 12, 25, 5), true),
        'Dinner at 08:30': ('Dinner', DateTime(2026, 12, 24, 20, 30), true),
      });
      expect(read('Meeting at 03:30 tomorrow').isSure, isFalse);
      expect(read('Meeting from 01:00 to 02:00 tomorrow').isSure, isFalse);
      expect(read('Take the pill at 00:30').isSure, isTrue);
    });

    test('"every day but Sunday" leaves Sunday out', () {
      for (final word in ['but', 'besides', 'without', 'except']) {
        final text = 'Take the pill every day $word Sunday at 5 pm';
        expect(item(text).title, 'Take the pill', reason: text);
        expect(item(text).recurrence, Recurrence.weekly([1, 2, 3, 4, 5, 6]),
            reason: text);
        expect(read(text).isSure, isTrue, reason: text);
      }
      final wake = item('Wake me up at 6 am every day but Sunday');
      expect(wake.title, 'Alarm');
      expect(wake.recurrence, Recurrence.weekly([1, 2, 3, 4, 5, 6]));
      expect(item('Take the pill every weekday but Friday').recurrence,
          Recurrence.weekly([1, 2, 3, 4]));
    });

    test('is shown first if AURA cannot repeat it like that', () {
      for (final text in [
        'Take medicine twice daily',
        'Take medicine 3 times daily',
        'Take medicine twice daily at 9 am',
        'Brush teeth twice every day',
        'Take medicine daily twice',
        'Take the pill nightly',
        'Pay the bill quarterly',
        'Drink water hourly',
        'Birthday of Asha every 5 June',
        'Pay the bill each June 5',
        'Call Raj in 3 working days',
        'Pay rent by month end',
      ]) {
        expect(read(text).isSure, isFalse, reason: text);
      }
    });

    test('"this time tomorrow" is the time it is now', () {
      expectRead(ItemType.task, {
        'Remind me this time tomorrow to call Raj': (
          'Call Raj',
          DateTime(2026, 12, 25, 12),
          true
        ),
        'Call Raj at the same time on Friday': (
          'Call Raj',
          DateTime(2026, 12, 25, 12),
          true
        ),
      });
      expect(read('Call them at the same time').isSure, isFalse);
    });

    test('a request can be a polite question', () {
      expectRead(ItemType.task, {
        'Can you remind me to call mom at 5?': (
          'Call mom',
          DateTime(2026, 12, 24, 17),
          true
        ),
        'Tell me to take my pills at 9 pm': (
          'Take my pills',
          DateTime(2026, 12, 24, 21),
          true
        ),
        'Pls remind me to call mom at 5': (
          'Call mom',
          DateTime(2026, 12, 24, 17),
          true
        ),
        'Remind me please to call mom at 5': (
          'Call mom',
          DateTime(2026, 12, 24, 17),
          true
        ),
        'Give me a reminder to call mom at 5': (
          'Call mom',
          DateTime(2026, 12, 24, 17),
          true
        ),
        'Notify me to call mom at 5': (
          'Call mom',
          DateTime(2026, 12, 24, 17),
          true
        ),
      });
      expectRead(ItemType.alarm, {
        'Could you wake me up at 6 tomorrow?': (
          'Alarm',
          DateTime(2026, 12, 25, 6),
          true
        ),
        'Can you set an alarm for 6 am?': (
          'Alarm',
          DateTime(2026, 12, 25, 6),
          true
        ),
      });
      for (final text in ['Can you tell me what is due?', 'Tell me a joke']) {
        expect(read(text).action, isA<NotAnAction>(), reason: text);
      }
    });

    test('a reminder that never comes is not saved as sure', () {
      for (final text in [
        // Before what time?
        'Meeting tomorrow remind me 30 minutes before',
        'Remind me 2 hours before the exam on Friday',
        'Set a reminder to pay the rent',
        'Notify me to pay the rent',
      ]) {
        expect(read(text).isSure, isFalse, reason: text);
      }
      expect(read('Exam on Friday remind me 2 days before').isSure, isTrue);
    });

    test('a weekday is found after "remind me" and before "about"', () {
      final friday = DateTime(2026, 12, 25, 23, 59);
      expectRead(ItemType.task, {
        'Remind me Friday to call the bank': ('Call the bank', friday, true),
        'Remind me Friday about the gift': ('The gift', friday, true),
        'Call the bank Friday about the loan': (
          'Call the bank about the loan',
          friday,
          true
        ),
        'Meet Asha Friday for lunch at 1': (
          'Meet Asha for lunch',
          DateTime(2026, 12, 25, 13),
          true
        ),
      });
    });

    test('a weekday and its date are one day', () {
      final day = DateTime(2027, 1, 8, 17);
      expectRead(ItemType.task, {
        'Pay the fee by Friday 8 January at 5 pm': ('Pay the fee', day, true),
        'Pay the fee on Friday, January 8 at 5 pm': ('Pay the fee', day, true),
        'Pay the fee on Fri 8 Jan at 5 pm': ('Pay the fee', day, true),
        'Pay the fee on Friday the 8th at 5 pm': ('Pay the fee', day, true),
      });
      // The 9th is a Saturday.
      expect(read('Pay the fee on Friday 9 January').isSure, isFalse);
      expect(read('Pay the fee on Friday the 9th').isSure, isFalse);
      expect(read('Watch Friday the 8th tonight').isSure, isFalse);
    });

    test('knows more ways to say a time or a repetition', () {
      expectRead(ItemType.task, {
        'Call Raj in 1 h 30 min': (
          'Call Raj',
          DateTime(2026, 12, 24, 13, 30),
          true
        ),
        'Remind me Friday that the rent is due': (
          'The rent is due',
          DateTime(2026, 12, 25, 23, 59),
          true
        ),
        'Call Raj in 1h30': ('Call Raj', DateTime(2026, 12, 24, 13, 30), true),
        'Gym at 18h30': ('Gym', DateTime(2026, 12, 24, 18, 30), true),
        'Call Raj in about 20 minutes': (
          'Call Raj',
          DateTime(2026, 12, 24, 12, 20),
          true
        ),
        'Remind me in an hour or so to call Raj': (
          'Call Raj',
          DateTime(2026, 12, 24, 13),
          true
        ),
        'Weekly review every Sunday at 6 pm': (
          'Weekly review',
          DateTime(2026, 12, 27, 18),
          true
        ),
      });
      expect(item('Take tablets every single morning').recurrence,
          Recurrence.daily);
      final walk = item('Daily walk at 6 am');
      expect(walk.title, 'Daily walk');
      expect(walk.recurrence, Recurrence.daily);
      final water = item('Set a daily reminder to drink water at 9 am');
      expect(water.title, 'Drink water');
      expect(water.recurrence, Recurrence.daily);
      expect(
          read('Set a daily reminder to drink water at 9 am').isSure, isTrue);
    });

    test('is quick with everyday sentences', () {
      read('call mom at 5 pm');
      final watch = Stopwatch()..start();
      for (var i = 0; i < 100; i++) {
        read('call person number $i on friday at 5 pm');
      }
      expect(watch.elapsed, lessThan(const Duration(seconds: 2)));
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
