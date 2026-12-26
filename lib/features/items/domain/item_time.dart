import '../../../database/app_database.dart';
import 'recurrence.dart';

/// Something for a day without a time reminds in the morning.
const int allDayReminderHour = 9;

/// What an item is. Stored as the pair `category` and `kind`.
enum ItemType {
  task('reminder', 'task'),
  event('reminder', 'event'),
  alarm('alarm', 'generic'),
  note('reminder', 'note');

  const ItemType(this.category, this.kind);

  final String category;
  final String kind;
}

enum ItemPriority {
  high,
  medium,
  low;

  static ItemPriority parse(String? name) =>
      values.where((p) => p.name == name).firstOrNull ?? medium;
}

/// The only place that decides when an item is due and whether it is late.
extension ItemTime on Item {
  ItemType get type {
    if (category == 'alarm' || kind == 'alarm') return ItemType.alarm;
    if (category == 'note' || kind == 'note') return ItemType.note;
    return kind == 'event' ? ItemType.event : ItemType.task;
  }

  bool get isOpen => status == 'pending' && deletedAt == null;
  bool get isDone => status == 'completed';
  bool get isSubtask => parentId != null;

  /// Whether AURA may have to notify about this item.
  bool get reminderMayCome =>
      isOpen && type != ItemType.note && storedTime != null;

  /// The time as saved. For a repeating item, this is its first occurrence
  /// that has not been completed.
  DateTime? get storedTime {
    final ms = switch (type) {
      ItemType.alarm => fireAt,
      ItemType.event => startTime ?? deadline ?? fireAt,
      ItemType.task || ItemType.note => deadline ?? fireAt ?? startTime,
    };
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  DateTime? get storedEnd {
    final ms = endTime;
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Recurrence? get recurrence =>
      isRecurring ? Recurrence.parse(recurrenceRule, anchor: storedTime) : null;

  /// The occurrence that matters at [now].
  ///
  /// For a repeating item that is today's occurrence if there is one, else the
  /// last one that was missed, else the next. An event is not missed but over.
  DateTime? timeAt(DateTime now) {
    final first = storedTime;
    final rule = recurrence;
    if (first == null || rule == null || first.isAfter(now)) return first;
    final today = DateTime(now.year, now.month, now.day);
    if (type != ItemType.task) return rule.firstFrom(today, time: first);
    return timeToComplete(now);
  }

  /// The occurrence that is done if the user says so at [now]: the one of
  /// today, else the last one, also for an event.
  DateTime? timeToComplete(DateTime now) {
    final first = storedTime;
    final rule = recurrence;
    if (first == null || rule == null || first.isAfter(now)) return first;
    final today = DateTime(now.year, now.month, now.day);
    if (rule.includes(today)) return rule.firstFrom(today, time: first);
    final last = rule.lastUntil(now, time: first);
    return last.isBefore(first) ? first : last;
  }

  /// Whether the item was due before [now] and is still open. Only tasks can
  /// be late: an alarm has rung and an event has passed.
  bool isOverdueAt(DateTime now) {
    if (type != ItemType.task || !isOpen) return false;
    final due = timeAt(now);
    if (due == null) return false;
    return isAllDay ? dayOf(due).isBefore(dayOf(now)) : due.isBefore(now);
  }

  /// Whether this is an event that has taken place. One that repeats goes on,
  /// and one without an end lasts until its day is over.
  bool isOverAt(DateTime now) {
    final start = storedTime;
    if (type != ItemType.event || recurrence != null || start == null) {
      return false;
    }
    return storedEnd?.isBefore(now) ?? dayOf(start).isBefore(dayOf(now));
  }

  /// The time this item has on the calendar day [day], or null if it is not on
  /// that day.
  DateTime? timeOn(DateTime day) {
    final first = storedTime;
    if (first == null) return null;
    final rule = recurrence;
    if (rule == null) return dayOf(first) == dayOf(day) ? first : null;
    if (dayOf(day).isBefore(dayOf(first)) || !rule.includes(day)) return null;
    return DateTime(day.year, day.month, day.day, first.hour, first.minute);
  }

  /// Whether its time came after it was last changed, so it has reminded.
  bool hasRemindedAt(DateTime now) {
    final time = storedTime;
    if (time == null) return false;
    final due = isAllDay ? morningOf(time) : time;
    return !due.isAfter(now) && updatedAt < due.millisecondsSinceEpoch;
  }

  /// Whether it was snoozed and will remind again.
  bool isSnoozedAt(DateTime now) =>
      (snoozedUntil ?? 0) > now.millisecondsSinceEpoch;

  /// When this alarm rings next, or null if it does not.
  DateTime? nextRing(DateTime now) {
    if (!isOpen) return null;
    if (isSnoozedAt(now)) {
      return DateTime.fromMillisecondsSinceEpoch(snoozedUntil!);
    }
    final time = storedTime;
    if (time == null || time.isAfter(now)) return time;
    return recurrence?.firstFrom(now.add(const Duration(seconds: 1)),
        time: time);
  }
}

/// When something for [day] without a time reminds.
DateTime morningOf(DateTime day) =>
    DateTime(day.year, day.month, day.day, allDayReminderHour);

/// Whether something for [day] without a time is not reminded of any more.
bool isTooLateToRemind(DateTime day, DateTime now) =>
    dayOf(day) == dayOf(now) && !morningOf(day).isAfter(now);

/// The next moment after [now] at which a clock shows the time of [time].
DateTime nextTimeLike(DateTime time, DateTime now) {
  DateTime on(int day) =>
      DateTime(now.year, now.month, day, time.hour, time.minute);
  return on(now.day).isAfter(now) ? on(now.day) : on(now.day + 1);
}

DateTime dayOf(DateTime time) => DateTime(time.year, time.month, time.day);
