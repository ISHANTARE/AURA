import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('without a time, reminders within one day become one', () {
    final draft = ItemDraft(
      type: ItemType.task,
      title: 'a',
      time: DateTime(2026, 12, 25, 10),
      reminders: const {0, 30, 1440},
    ).movedTo(DateTime(2026, 12, 25, 23, 59), allDay: true);
    expect(draft.reminders, {0, 1440});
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
