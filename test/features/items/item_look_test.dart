import 'package:aura/core/time/time_text.dart';
import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/presentation/item_look.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/items.dart';

void main() {
  /// Thursday, one in the afternoon.
  final now = DateTime(2026, 12, 24, 13);
  const text = TimeText(use24Hour: true);

  ({Item before, ItemDraft after}) move(int hour,
          {bool allDay = false, Set<int> reminders = const {0}}) =>
      (
        before: makeItem(
            time: DateTime(2026, 12, 23, hour), allDay: allDay || hour == 0),
        after: ItemDraft.of(
            makeItem(
                time: allDay || hour < 13
                    ? endOfDay(now)
                    : DateTime(2026, 12, 24, hour),
                allDay: allDay || hour < 13),
            reminders: reminders),
      );

  test('one that moves to today says what it loses', () {
    String? say(({Item before, ItemDraft after}) moved, [DateTime? at]) =>
        problemAfterMove([moved], now: at ?? now, text: text);

    expect(say(move(10)),
        '10:00 has passed, so it has no time now and no reminder will come.');
    expect(say(move(10, reminders: const {})),
        '10:00 has passed, so it has no time now.');
    expect(say(move(10), DateTime(2026, 12, 24, 8)),
        '10:00 has passed, so it has no time now.');
    expect(say(move(0, allDay: true)),
        '09:00 has passed, so no reminder will come.');
    expect(say(move(16)), isNull);
  });

  test('several are counted', () {
    String? say(List<int> hours) =>
        problemAfterMove([for (final h in hours) move(h)],
            now: now, text: text);

    expect(say([10, 16, 22]),
        '1 of 3 gets no reminder, because its time has passed.');
    expect(say([10, 11, 22]),
        '2 of 3 get no reminder, because their times have passed.');
    expect(say([10, 11]),
        'They get no reminder, because their times have passed.');
    expect(say([16, 22]), isNull);
  });
}
