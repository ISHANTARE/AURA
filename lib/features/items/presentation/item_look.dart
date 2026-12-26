import 'package:flutter/material.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/time_text.dart';
import '../../../database/app_database.dart';
import '../domain/item_draft.dart';
import '../domain/item_time.dart';

extension ItemTypeLook on ItemType {
  String get label => switch (this) {
        ItemType.task => 'Task',
        ItemType.event => 'Event',
        ItemType.alarm => 'Alarm',
        ItemType.note => 'Note',
      };

  IconData get icon => switch (this) {
        ItemType.task => AppIcons.task,
        ItemType.event => AppIcons.event,
        ItemType.alarm => AppIcons.alarm,
        ItemType.note => AppIcons.note,
      };

  Color colorIn(BuildContext context) => this == ItemType.event
      ? StatusColors.of(context).event
      : Theme.of(context).colorScheme.primary;
}

extension ItemPriorityLook on ItemPriority {
  String get label => switch (this) {
        ItemPriority.high => 'High',
        ItemPriority.medium => 'Normal',
        ItemPriority.low => 'Low',
      };
}

extension DraftLook on ItemDraft {
  /// Asked before it is thrown away. It names the item, because the page of
  /// another one may be in front.
  String get discardQuestion {
    final name = title.trim();
    return name.isEmpty
        ? 'Discard this ${type.label.toLowerCase()}?'
        : 'Discard “${name.characters.length > 40 ? '${name.characters.take(37)}…' : name}”?';
  }
}

/// "At the time", "30 minutes before", "2 days before".
String reminderLabel(int minutes) {
  String count(int n, String unit) => '$n $unit${n == 1 ? '' : 's'} before';
  if (minutes == 0) return 'At the time';
  if (minutes % (24 * 60) == 0) return count(minutes ~/ (24 * 60), 'day');
  if (minutes % 60 == 0) return count(minutes ~/ 60, 'hour');
  return count(minutes, 'minute');
}

/// Said where the user counts on a reminder that cannot come any more, or null
/// if there is no need.
String? noReminderText(
  ItemDraft draft, {
  required DateTime now,
  required TimeText text,
}) {
  final time = draft.time;
  if (time == null || !draft.isTooLateToRemind(now)) return null;
  final what = draft.allDay && dayOf(time) == dayOf(now)
      ? text.time(morningOf(time))
      : 'This time';
  return '$what has passed, so no reminder will come.';
}

/// What items lose that were [moved] to another day, or null.
String? problemAfterMove(
  List<({Item before, ItemDraft after})> moved, {
  required DateTime now,
  required TimeText text,
}) {
  final silent = moved.where((m) => m.after.isTooLateToRemind(now)).length;
  if (moved case [final one]) {
    final time = one.before.storedTime;
    if (time == null || one.before.isAllDay || !one.after.allDay) {
      return noReminderText(one.after, now: now, text: text);
    }
    return '${text.time(time)} has passed, so it has no time now'
        '${silent == 0 ? '' : ' and no reminder will come'}.';
  }
  return switch (silent) {
    0 => null,
    1 => '1 of ${moved.length} gets no reminder, because its time has passed.',
    _ => '${silent == moved.length ? 'They' : '$silent of ${moved.length}'} '
        'get no reminder, because their times have passed.',
  };
}

/// When the item is due, in a few words, or null if it has no time.
String? whenLabel(Item item, {required DateTime now, required TimeText text}) {
  final time = item.timeAt(now);
  if (time == null) return null;
  final rule = item.recurrence;
  if (rule == null) {
    return text.dayAndTime(time, now: now, allDay: item.isAllDay);
  }
  return item.isAllDay ? rule.label : '${rule.label}, ${text.time(time)}';
}
