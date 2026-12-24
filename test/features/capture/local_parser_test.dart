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
      'meeting on Monday at 10 a.m.': DateTime(2026, 12, 28, 10),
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
}
