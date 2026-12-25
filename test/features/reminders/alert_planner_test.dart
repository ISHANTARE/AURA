import 'package:aura/core/time/time_text.dart';
import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/reminders/domain/alert.dart';
import 'package:aura/features/reminders/domain/alert_planner.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/items.dart';

void main() {
  /// Thursday, noon.
  final now = DateTime(2026, 12, 24, 12);
  const off = AlertPreferences(briefing: false, nudges: false);

  List<Alert> plan(
    List<Item> items, {
    Map<String, List<int>> reminders = const {},
    AlertPreferences preferences = off,
    DateTime? at,
  }) =>
      planAlerts(
        items: items,
        reminders: {
          for (final i in items) i.id: const [0],
          ...reminders
        },
        now: at ?? now,
        text: const TimeText(use24Hour: true),
        preferences: preferences,
      );

  group('a single task', () {
    test('reminds at its time and before it, and says when it is due', () {
      final alerts = plan(
        [makeItem(time: DateTime(2026, 12, 25, 17, 30))],
        reminders: {
          'item': [0, 60, 1440]
        },
      );

      expect(alerts.map((a) => a.at), [
        DateTime(2026, 12, 24, 17, 30),
        DateTime(2026, 12, 25, 16, 30),
        DateTime(2026, 12, 25, 17, 30),
      ]);
      expect(alerts.map((a) => a.body),
          ['Due tomorrow at 17:30', 'Due at 17:30', 'Due now']);
      expect(alerts.every((a) => a.kind == AlertKind.reminder), isTrue);
      expect(alerts.every((a) => a.repeatDays.isEmpty), isTrue);
    });

    test('never announces a moment that has already passed', () {
      final alerts = plan(
        [makeItem(time: now.add(const Duration(minutes: 20)))],
        reminders: {
          'item': [0, 30]
        },
      );

      expect(alerts.single.at, now.add(const Duration(minutes: 20)));
    });

    test('due within a minute still reminds', () {
      final alerts = plan(
        [makeItem(time: DateTime(2026, 12, 24, 12, 0, 40))],
        at: DateTime(2026, 12, 24, 12, 0, 10),
      );

      expect(alerts.single.at, DateTime(2026, 12, 24, 12, 0, 40));
    });

    test('reminds when it is due if the chosen moment has passed', () {
      final alerts = plan(
        [makeItem(time: DateTime(2026, 12, 24, 12, 20), updatedAt: now)],
        reminders: {
          'item': [30, 60]
        },
        at: DateTime(2026, 12, 24, 12),
      );

      expect(alerts.single.at, DateTime(2026, 12, 24, 12, 20));
      expect(alerts.single.body, 'Due now');
    });

    test('does not remind again when an early reminder has come', () {
      final alerts = plan(
        [
          makeItem(
              time: DateTime(2026, 12, 24, 12, 20),
              updatedAt: DateTime(2026, 12, 23)),
        ],
        reminders: {
          'item': [30]
        },
      );

      expect(alerts, isEmpty);
    });

    test('is silent without reminders, when done, and when it is a note', () {
      final time = now.add(const Duration(hours: 1));
      expect(plan([makeItem(time: time)], reminders: {'item': []}), isEmpty);
      expect(plan([makeItem(time: time, status: 'completed')]), isEmpty);
      expect(plan([makeItem(type: ItemType.note)]), isEmpty);
    });

    test('tells Android whether its time counts or only its day', () {
      final time = DateTime(2026, 12, 26, 9);
      expect(plan([makeItem(time: time)]).single.toMap()['isAllDay'], isFalse);
      expect(plan([makeItem(time: time, allDay: true)]).single.toMap(),
          containsPair('isAllDay', true));
    });

    test('for a day without a time reminds in the morning', () {
      final alerts = plan(
        [makeItem(time: DateTime(2026, 12, 26, 23, 59), allDay: true)],
        reminders: {
          'item': [0, 1440]
        },
      );

      expect(alerts.map((a) => a.at),
          [DateTime(2026, 12, 25, 9), DateTime(2026, 12, 26, 9)]);
      expect(alerts.map((a) => a.body), ['Due tomorrow', 'Due today']);

      final early = plan(
        [makeItem(time: DateTime(2026, 12, 29, 23, 59), allDay: true)],
        reminders: {
          'item': [4 * 1440]
        },
      );
      expect(early.single.body, startsWith('Due Tue'));
    });

    test('a snooze adds one alert and leaves the others alone', () {
      final alerts = plan([
        makeItem(
          time: DateTime(2026, 12, 24, 18),
          snoozedUntil: DateTime(2026, 12, 24, 12, 30),
        ),
      ]);

      expect(alerts.map((a) => a.at),
          [DateTime(2026, 12, 24, 12, 30), DateTime(2026, 12, 24, 18)]);
    });
  });

  test('an event names its start and its place', () {
    final alerts = plan(
      [
        makeItem(
            type: ItemType.event,
            time: DateTime(2026, 12, 24, 15),
            place: 'Room 4')
      ],
      reminders: {
        'item': [15]
      },
    );

    expect(alerts.single.body, 'Starts at 15:00 · Room 4');
  });

  group('a repeating item', () {
    test('is handed to Android as a repeating alert', () {
      final alert = plan([
        makeItem(time: DateTime(2026, 12, 21, 8), repeat: 'DAYS:1,4,5'),
      ]).single;

      expect(alert.at, DateTime(2026, 12, 25, 8));
      expect(alert.repeatDays, {1, 4, 5});
    });

    test('that reminds the evening before repeats on the evenings before', () {
      final alert = plan(
        [makeItem(time: DateTime(2026, 12, 28, 0, 30), repeat: 'DAYS:1,3')],
        reminders: {
          'item': [60]
        },
      ).single;

      expect(alert.at, DateTime(2026, 12, 27, 23, 30));
      expect(alert.repeatDays, {7, 2});
      expect(alert.body, 'Due tomorrow at 00:30');
    });

    test('says how many days are left, as no date is right every week', () {
      final alert = plan(
        [
          makeItem(
              type: ItemType.event,
              time: DateTime(2026, 12, 28, 17, 30),
              repeat: 'DAYS:1,3'),
        ],
        reminders: {
          'item': [2880]
        },
      ).single;
      expect(alert.body, 'Starts in 2 days at 17:30');
      final allDay = plan(
        [
          makeItem(
              time: DateTime(2026, 12, 28, 23, 59),
              allDay: true,
              repeat: 'DAYS:1'),
        ],
        reminders: {
          'item': [2880]
        },
      ).single;
      expect(allDay.body, 'Due in 2 days');
    });

    test('made shortly before its time still reminds that day', () {
      for (final repeat in ['daily', 'DAYS:4', 'MONTHLY:24']) {
        List<Alert> alerts(DateTime updatedAt) => plan(
              [
                makeItem(
                    time: DateTime(2026, 12, 24, 12, 15),
                    repeat: repeat,
                    updatedAt: updatedAt),
              ],
              reminders: {
                'item': [30, 60]
              },
            );
        final first = alerts(now).first;
        expect(first.at, DateTime(2026, 12, 24, 12, 15), reason: repeat);
        expect(first.body, 'Due now');
        expect(first.repeatDays, isEmpty);

        // Here the early reminder has come already.
        expect(
            alerts(DateTime(2026, 12, 20))
                .first
                .at
                .isAfter(DateTime(2026, 12, 25)),
            isTrue,
            reason: repeat);
      }
    });

    test('does not remind again on a day that is already done', () {
      // Completing today's occurrence moved the time to tomorrow.
      final alert = plan([
        makeItem(time: DateTime(2026, 12, 25, 18), repeat: 'daily'),
      ]).single;

      expect(alert.at, DateTime(2026, 12, 25, 18));
    });

    test('once a month is planned three months ahead', () {
      final alerts = plan([
        makeItem(time: DateTime(2026, 1, 31, 10), repeat: 'MONTHLY:31'),
      ]);

      expect(alerts.map((a) => a.at), [
        DateTime(2026, 12, 31, 10),
        DateTime(2027, 1, 31, 10),
        DateTime(2027, 2, 28, 10),
      ]);
    });
  });

  group('an alarm', () {
    test('rings at its time, with its own sound', () {
      final alarm = makeItem(
        type: ItemType.alarm,
        title: 'Wake up',
        time: DateTime(2026, 12, 25, 6),
        repeat: 'DAYS:1,2,3,4,5',
      ).copyWith(soundUri: const Value('content://ring'));

      final alert = plan([alarm], reminders: {'item': []}).single;

      expect(alert.kind, AlertKind.alarm);
      expect(alert.at, DateTime(2026, 12, 25, 6));
      expect(alert.repeatDays, {1, 2, 3, 4, 5});
      expect(alert.soundUri, 'content://ring');
    });

    test('from the past stays quiet', () {
      expect(
        plan([
          makeItem(type: ItemType.alarm, time: DateTime(2026, 12, 24, 7)),
        ]),
        isEmpty,
      );
    });

    test('that is off does not ring', () {
      expect(
        plan([
          makeItem(
              type: ItemType.alarm,
              time: DateTime(2026, 12, 25, 7),
              repeat: 'daily',
              status: 'completed'),
        ]),
        isEmpty,
      );
    });
  });

  group('the briefing', () {
    const briefing = AlertPreferences(nudges: false);

    test('counts what is due that day and names the first', () {
      final alerts = plan(
        [
          makeItem(id: 'Late', time: DateTime(2026, 12, 25, 23)),
          makeItem(id: 'Early', time: DateTime(2026, 12, 25, 9)),
          makeItem(id: 'Old', time: DateTime(2026, 12, 20, 9)),
          makeItem(
              id: 'Alarm',
              type: ItemType.alarm,
              time: DateTime(2026, 12, 25, 6)),
        ],
        reminders: {'Late': [], 'Early': [], 'Old': []},
        preferences: briefing,
      ).where((a) => a.kind == AlertKind.briefing).toList();

      expect(alerts.first.at, DateTime(2026, 12, 25, 7));
      expect(alerts.first.title, '2 today, 1 overdue');
      expect(alerts.first.body, 'First: Early, 09:00');
      expect(alerts, hasLength(7), reason: 'the old one stays overdue');
    });

    test('stays away on a day with nothing in it', () {
      expect(plan([makeItem()], preferences: briefing), isEmpty);
    });

    test('comes at the hour the user chose, today if that is still ahead', () {
      final alerts = plan(
        [makeItem(time: DateTime(2026, 12, 24, 18))],
        reminders: {'item': []},
        preferences: const AlertPreferences(briefingHour: 13, nudges: false),
      );

      expect(alerts.first.at, DateTime(2026, 12, 24, 13));
    });
  });

  test('an important task without a date is mentioned after two quiet days',
      () {
    final alerts = plan(
      [
        makeItem(id: 'a', priority: 'high', updatedAt: now),
        makeItem(id: 'b', updatedAt: now),
      ],
      preferences: const AlertPreferences(briefing: false),
    );

    expect(alerts.single.itemId, 'a');
    expect(alerts.single.at.isBefore(DateTime(2026, 12, 26, 12)), isFalse);
    expect(alerts.single.at.isAfter(DateTime(2026, 12, 28)), isFalse);
    expect(alerts.single.at.hour, 17);
  });

  group('important tasks without a date', () {
    List<Alert> nudges(DateTime at, List<String> ids) => plan(
          [
            for (final id in ids)
              makeItem(
                  id: id, priority: 'high', updatedAt: DateTime(2026, 12, 1)),
          ],
          preferences: const AlertPreferences(briefing: false),
          at: at,
        );

    test('are mentioned even if the app is opened every day', () {
      var shown = 0;
      for (var day = 10; day < 20; day++) {
        final planned = nudges(DateTime(2026, 12, day, 9), ['a']);
        if (planned.any((a) => a.at == DateTime(2026, 12, day, 17))) shown++;
      }
      expect(shown, 5, reason: 'every second afternoon');
    });

    test('take turns, one in an afternoon', () {
      final planned =
          nudges(DateTime(2026, 12, 10, 9), ['a', 'b', 'c', 'd', 'e']);
      expect(planned.map((a) => a.itemId).toSet(), hasLength(planned.length));
      expect(planned.map((a) => a.at).toSet(), hasLength(planned.length));
      expect(planned.length, greaterThan(1));
    });
  });

  test('a long list keeps the soonest alerts within what Android allows', () {
    final alerts = plan([
      for (var i = 0; i < 600; i++)
        makeItem(id: '$i', time: now.add(Duration(hours: 600 - i))),
    ]);

    expect(alerts, hasLength(400));
    expect(alerts.first.at, now.add(const Duration(hours: 1)));
  });
}
