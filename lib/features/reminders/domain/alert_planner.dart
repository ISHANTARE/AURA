import 'dart:math';

import '../../../core/time/time_text.dart';
import '../../../database/app_database.dart';
import '../../items/domain/item_time.dart';
import 'alert.dart';

/// What the user chose in Settings about notifications.
class AlertPreferences {
  const AlertPreferences({
    this.briefingHour = 7,
    this.briefing = true,
    this.nudges = true,
  });

  final int briefingHour;
  final bool briefing;
  final bool nudges;
}

/// Works out every alert the phone should hold for the current items.
///
/// A pure function of its input: the same items and time always give the same
/// alerts. Nothing else in the app decides when to notify.
///
/// If the clock has just skipped some hours, [now] is what it would show
/// without that and [moment] is the time now. Then the plan also holds what
/// lay in between, in the past, and Android delivers it at once.
List<Alert> planAlerts({
  required List<Item> items,
  required Map<String, List<int>> reminders,
  required DateTime now,
  required TimeText text,
  AlertPreferences preferences = const AlertPreferences(),
  DateTime? moment,
}) {
  final planner = _Planner(now, moment ?? now, text);
  final open = items.where((i) => i.isOpen).toList();
  final alerts = [
    for (final item in open) ...planner.forItem(item, reminders[item.id] ?? []),
    if (preferences.briefing)
      ...planner.briefings(open, preferences.briefingHour),
    if (preferences.nudges) ...planner.nudges(open),
  ]..sort((a, b) => a.at.compareTo(b.at));
  // Android allows 500 alarms per app.
  return alerts.take(400).toList();
}

class _Planner {
  _Planner(this.now, this.moment, this.text);

  final DateTime now;
  final DateTime moment;
  final TimeText text;

  Iterable<Alert> forItem(Item item, List<int> minutesBefore) sync* {
    final snoozed = item.snoozedUntil;
    if (snoozed != null) {
      final at = DateTime.fromMillisecondsSinceEpoch(snoozed);
      // A snooze counts minutes, whatever the clock shows.
      if (at.isAfter(moment)) {
        final due = item.snoozedDue;
        yield _alert(
          item,
          'snooze',
          at,
          due: due == null
              ? item.timeAt(now)
              : DateTime.fromMillisecondsSinceEpoch(due),
          snoozed: true,
        );
      }
    }

    final stored = item.storedTime;
    if (stored == null || item.type == ItemType.note) return;
    final first = item.isAllDay ? morningOf(stored) : stored;
    final rule = item.recurrence;
    // An alarm rings at its time, whatever else was saved.
    final leads = item.type == ItemType.alarm ? {0} : minutesBefore.toSet();
    // "30 minutes before" something that is due in 20: remind when it is due.
    // But not if the reminder has come and nothing was changed since.
    var next = rule?.firstFrom(first, time: first) ?? first;
    if (rule != null && next.isBefore(now)) {
      next = rule.firstFrom(now, time: first);
    }
    if (next.isAfter(now) && leads.isNotEmpty) {
      final last = _before(next, leads.reduce(min));
      final edited = DateTime.fromMillisecondsSinceEpoch(item.updatedAt);
      if (!last.isAfter(now) && !edited.isBefore(last)) {
        yield _alert(item, 'late', next, due: next);
      }
    }

    for (final lead in leads) {
      DateTime before(DateTime due) => _before(due, lead);

      if (rule == null) {
        if (before(first).isAfter(now)) {
          yield _alert(item, '$lead', before(first), due: first);
        }
        continue;
      }

      var due = next;
      while (!before(due).isAfter(now)) {
        due = rule.firstFrom(due.add(const Duration(minutes: 1)), time: first);
      }
      if (rule.dayOfMonth == null) {
        // The same number of days earlier, Android repeats it by itself.
        final daysEarlier = dayOf(due).difference(dayOf(before(due))).inHours;
        yield _alert(
          item,
          '$lead',
          before(due),
          due: due,
          repeatDays: {
            for (final d in rule.weekdays)
              (d - 1 - (daysEarlier / 24).round()) % 7 + 1,
          },
        );
      } else {
        // Months cannot be repeated by Android, so plan a few ahead.
        for (var i = 0; i < 3; i++) {
          yield _alert(item, '$lead.$i', before(due), due: due);
          due = rule.firstFrom(due.add(const Duration(days: 1)), time: first);
        }
      }
    }
  }

  /// On the clock, so that "a day before" 9:00 is 9:00, also in the night when
  /// the clocks change.
  static DateTime _before(DateTime due, int lead) => DateTime(
      due.year,
      due.month,
      due.day,
      due.hour,
      due.minute - lead,
      due.second,
      due.millisecond);

  Alert _alert(
    Item item,
    String key,
    DateTime at, {
    required DateTime? due,
    Set<int> repeatDays = const {},
    bool snoozed = false,
  }) {
    final isAlarm = item.type == ItemType.alarm;
    return Alert(
      id: '${item.id}/$key',
      at: at,
      kind: isAlarm ? AlertKind.alarm : AlertKind.reminder,
      title: item.title,
      body: isAlarm
          ? (snoozed ? 'Snoozed alarm' : 'Alarm')
          : _body(item, at, due, repeats: repeatDays.isNotEmpty),
      route: isAlarm ? '/alarms' : '/item/${item.id}',
      itemId: item.id,
      dueAt: due,
      isAllDay: item.isAllDay,
      repeatDays: repeatDays,
      soundUri: item.soundUri,
    );
  }

  /// Says when the item is due as seen from the moment the alert appears.
  String _body(Item item, DateTime at, DateTime? due, {required bool repeats}) {
    final place = item.location;
    final where = place == null || place.isEmpty ? '' : ' · $place';
    if (due == null) return 'Reminder$where';
    final isEvent = item.type == ItemType.event;
    final days = (dayOf(due).difference(dayOf(at)).inHours / 24).round();
    if (repeats && days > 1) {
      // Android shows the same text every time, so it cannot name a date.
      final time = item.isAllDay ? '' : ' at ${text.time(due)}';
      return '${isEvent ? 'Starts' : 'Due'} in $days days$time$where';
    }
    if (item.isAllDay) {
      return '${isEvent ? '' : 'Due '}${text.day(due, now: at)}$where'
          .replaceFirst('Due Today', 'Due today')
          .replaceFirst('Due Tomorrow', 'Due tomorrow');
    }
    if (due == at) return '${isEvent ? 'Starts now' : 'Due now'}$where';
    final when = dayOf(due) == dayOf(at)
        ? 'at ${text.time(due)}'
        : text
            .dayAndTime(due, now: at)
            .replaceFirst('Tomorrow, ', 'tomorrow at ')
            .replaceFirst('Yesterday, ', 'yesterday at ');
    return '${isEvent ? 'Starts' : 'Due'} $when$where';
  }

  /// One summary for each of the next seven mornings that has something in it.
  /// The text is written again whenever an item changes.
  Iterable<Alert> briefings(List<Item> open, int hour) sync* {
    final tasks = open.where((i) =>
        !i.isSubtask && (i.type == ItemType.task || i.type == ItemType.event));
    final today = DateTime(now.year, now.month, now.day, hour);
    final start = today.isAfter(now) ? 0 : 1;
    for (var i = start; i < start + 7; i++) {
      final at = DateTime(now.year, now.month, now.day + i, hour);
      final due = [
        for (final item in tasks)
          if (item.timeOn(at) case final time?) (item: item, time: time),
      ]..sort((a, b) => a.item.isAllDay == b.item.isAllDay
          ? a.time.compareTo(b.time)
          : (a.item.isAllDay ? 1 : -1));
      final late = tasks.where((t) => t.isOverdueAt(dayOf(at))).length;
      if (due.isEmpty && late == 0) continue;
      final next = due.firstOrNull;
      yield Alert(
        id: 'briefing/${at.year}-${at.month}-${at.day}',
        at: at,
        kind: AlertKind.briefing,
        title: due.isEmpty
            ? '$late overdue'
            : '${due.length} today${late == 0 ? '' : ', $late overdue'}',
        body: next == null
            ? 'Take a moment to plan ${late == 1 ? 'it' : 'them'}.'
            : next.item.isAllDay
                ? 'First: ${next.item.title}'
                : 'First: ${next.item.title}, ${text.time(next.time)}',
        route: '/',
      );
    }
  }

  /// Important tasks without a date are easy to forget. Every second
  /// afternoon, one of those that had two quiet days is mentioned.
  ///
  /// Whose turn it is depends on the calendar only, because this runs again
  /// every time the app is used.
  Iterable<Alert> nudges(List<Item> open) sync* {
    final waiting = open
        .where((i) =>
            i.type == ItemType.task &&
            !i.isSubtask &&
            i.storedTime == null &&
            ItemPriority.parse(i.priority) == ItemPriority.high)
        .toList()
      ..sort((a, b) => a.updatedAt.compareTo(b.updatedAt));
    final mentioned = <String>{};
    for (var i = 0; i < 10 && mentioned.length < 3; i++) {
      final at = DateTime(now.year, now.month, now.day + i, 17);
      final day = DateTime.utc(at.year, at.month, at.day)
          .difference(DateTime.utc(2000))
          .inDays;
      if (waiting.isEmpty || day.isOdd || !at.isAfter(now)) continue;
      final item = waiting[day ~/ 2 % waiting.length];
      final quiet = DateTime.fromMillisecondsSinceEpoch(item.updatedAt)
          .add(const Duration(days: 2));
      if (at.isBefore(quiet) || !mentioned.add(item.id)) continue;
      yield Alert(
        id: 'nudge/${item.id}',
        at: at,
        kind: AlertKind.nudge,
        title: item.title,
        body: 'Still open, and marked important. Give it a date?',
        route: '/item/${item.id}',
        itemId: item.id,
      );
    }
  }
}
