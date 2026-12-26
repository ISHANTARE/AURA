import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('says what is missing, and finds a name where one can do without', () {
    ItemDraft draft(ItemType type, {String title = '', String? notes}) =>
        ItemDraft(type: type, title: title, notes: notes);
    final at7 = DateTime(2026, 12, 25, 7);
    expect(draft(ItemType.task).missing, 'Give it a name first');
    expect(draft(ItemType.event, notes: 'x').missing, 'Give it a name first');
    expect(draft(ItemType.note).missing, 'Write something first');
    expect(draft(ItemType.alarm, title: 'Up').missing,
        'Choose a time for the alarm');
    expect(draft(ItemType.task, title: 'a').missing, isNull);
    expect(draft(ItemType.alarm).copyWith(time: at7).missing, isNull);
    expect(draft(ItemType.note, notes: 'x').missing, isNull);

    expect(draft(ItemType.note, notes: ' One\ntwo').named.title, 'One');
    expect(draft(ItemType.alarm).named.title, 'Alarm');
    expect(draft(ItemType.note, title: 'Mine', notes: 'x').named.title, 'Mine');
  });

  test('without a time, reminders within one day become one', () {
    final draft = ItemDraft(
      type: ItemType.task,
      title: 'a',
      time: DateTime(2026, 12, 25, 10),
      reminders: const {0, 30, 1440},
    ).movedTo(DateTime(2026, 12, 25, 23, 59), allDay: true);
    expect(draft.reminders, {0, 1440});
  });

  test('knows when it is too late for a reminder', () {
    final now = DateTime(2026, 12, 25, 12);
    ItemDraft at(DateTime? time, {bool allDay = false}) =>
        ItemDraft(type: ItemType.task, title: 'a', time: time, allDay: allDay);
    final noon = DateTime(2026, 12, 25, 12);
    expect(at(noon).isTooLateToRemind(now), isTrue);
    expect(at(noon.add(const Duration(minutes: 1))).isTooLateToRemind(now),
        isFalse);
    // A day reminds at nine in the morning.
    final today = DateTime(2026, 12, 25, 23, 59);
    expect(at(today, allDay: true).isTooLateToRemind(now), isTrue);
    expect(at(today, allDay: true).isTooLateToRemind(DateTime(2026, 12, 25, 8)),
        isFalse);
    expect(at(DateTime(2026, 12, 26), allDay: true).isTooLateToRemind(now),
        isFalse);

    expect(at(null).isTooLateToRemind(now), isFalse);
    expect(
        at(noon).copyWith(reminders: const {}).isTooLateToRemind(now), isFalse,
        reason: 'the user wants none');
    expect(
        at(noon).copyWith(recurrence: Recurrence.daily).isTooLateToRemind(now),
        isFalse);
    expect(
        at(noon).copyWith(type: ItemType.alarm).isTooLateToRemind(now), isFalse,
        reason: 'an alarm rings the next day');
  });

  test('an alarm for a moment that has passed is for the next one', () {
    final now = DateTime(2026, 12, 25, 12);
    ItemDraft alarm(DateTime time) =>
        ItemDraft(type: ItemType.alarm, title: 'a', time: time);
    expect(alarm(DateTime(2026, 12, 25, 7)).ringingAfter(now).time,
        DateTime(2026, 12, 26, 7));
    expect(alarm(DateTime(2026, 12, 25, 13)).ringingAfter(now).time,
        DateTime(2026, 12, 25, 13));
    expect(
        alarm(DateTime(2026, 12, 25, 7))
            .copyWith(recurrence: Recurrence.daily)
            .ringingAfter(now)
            .time,
        DateTime(2026, 12, 25, 7));
    expect(
        alarm(DateTime(2026, 12, 25, 7))
            .copyWith(type: ItemType.task)
            .ringingAfter(now)
            .time,
        DateTime(2026, 12, 25, 7));
  });

  group('a new time of day', () {
    /// Thursday, noon.
    final now = DateTime(2026, 12, 24, 12);
    DateTime? timeAt(
      int hour, {
      ItemType type = ItemType.alarm,
      DateTime? time,
      bool allDay = false,
      Recurrence? recurrence,
    }) =>
        ItemDraft(
                type: type,
                title: '',
                time: time,
                allDay: allDay,
                recurrence: recurrence)
            .at(hour: hour, minute: 0, now: now)
            .time;

    test('is the next moment at which the clock shows it', () {
      expect(timeAt(15), DateTime(2026, 12, 24, 15));
      expect(timeAt(9), DateTime(2026, 12, 25, 9));
      expect(timeAt(9, type: ItemType.task), DateTime(2026, 12, 25, 9));
    });

    test('brings an alarm back to today that would ring tomorrow', () {
      expect(timeAt(15, time: DateTime(2026, 12, 25, 9)),
          DateTime(2026, 12, 24, 15));
    });

    test('keeps the day that the user chose', () {
      expect(timeAt(15, time: DateTime(2026, 12, 30, 9)),
          DateTime(2026, 12, 30, 15));
      expect(
          timeAt(9, type: ItemType.task, time: DateTime(2026, 12, 24, 23, 59)),
          DateTime(2026, 12, 24, 9));
      expect(timeAt(15, time: DateTime(2026, 12, 25, 23, 59), allDay: true),
          DateTime(2026, 12, 25, 15));
    });

    test('does not leave an alarm on a day that is over', () {
      expect(timeAt(15, time: DateTime(2026, 12, 20, 9)),
          DateTime(2026, 12, 24, 15));
      expect(timeAt(9, time: DateTime(2026, 12, 20, 23, 59), allDay: true),
          DateTime(2026, 12, 25, 9));
    });

    test('starts a repeating alarm with the next day it rings on', () {
      expect(
          timeAt(15,
              time: DateTime(2026, 12, 25, 9), recurrence: Recurrence.daily),
          DateTime(2026, 12, 24, 15));
      final mondays = Recurrence.weekly(const [DateTime.monday]);
      expect(timeAt(9, time: DateTime(2026, 12, 28, 7), recurrence: mondays),
          DateTime(2026, 12, 28, 9));
    });

    test('is no longer "all day", and an event keeps its length', () {
      final draft = ItemDraft(
        type: ItemType.event,
        title: '',
        time: DateTime(2026, 12, 30, 9),
        end: DateTime(2026, 12, 30, 11),
      ).at(hour: 14, minute: 30, now: now);
      expect(draft.time, DateTime(2026, 12, 30, 14, 30));
      expect(draft.end, DateTime(2026, 12, 30, 16, 30));
      expect(
          ItemDraft(
                  type: ItemType.task,
                  title: '',
                  time: DateTime(2026, 12, 30, 23, 59),
                  allDay: true)
              .at(hour: 14, minute: 30, now: now)
              .allDay,
          isFalse);
    });
  });
}
