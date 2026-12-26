import 'package:flutter/material.dart';

import '../../../core/navigation/leave_guard.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/layout.dart';
import '../domain/recurrence.dart';
import 'item_look.dart';

/// Null as [recurrence] means "never".
typedef RepeatChoice = ({Recurrence? recurrence});

/// Lets the user choose how often an item repeats. [day] is the day it is on.
///
/// Returns null if nothing was chosen. Days that were chosen count, however
/// the sheet is closed.
Future<RepeatChoice?> showRepeatSheet(
  BuildContext context, {
  required Recurrence? current,
  required DateTime day,
}) async {
  RepeatChoice? choice;
  await showSheet<void>(
    context,
    builder: (_) => _RepeatSheet(
        current: current, day: day, onChanged: (value) => choice = value),
  );
  return choice;
}

class _RepeatSheet extends StatefulWidget {
  const _RepeatSheet({
    required this.current,
    required this.day,
    required this.onChanged,
  });

  final Recurrence? current;
  final DateTime day;
  final ValueChanged<RepeatChoice?> onChanged;

  @override
  State<_RepeatSheet> createState() => _RepeatSheetState();
}

class _RepeatSheetState extends State<_RepeatSheet> {
  static const _letters = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  late final Set<int> _days = {...?widget.current?.weekdays};

  void _choose(Recurrence? rule) {
    widget.onChanged((recurrence: rule));
    closePage(context);
  }

  void _toggle(int day, bool isOn) {
    setState(() => isOn ? _days.add(day) : _days.remove(day));
    widget.onChanged(
        _days.isEmpty ? null : (recurrence: Recurrence.weekly(_days)));
  }

  @override
  Widget build(BuildContext context) {
    // "On the 31st" is on the 28th in February.
    final day = widget.current?.dayOfMonth ?? widget.day.day;
    final options = <(String, Recurrence?)>[
      ('Never', null),
      ('Every day', Recurrence.daily),
      ('Weekdays', Recurrence.weekly([1, 2, 3, 4, 5])),
      ('Every month on day $day', Recurrence.monthly(day)),
    ];
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(Gaps.l, 0, Gaps.l, Gaps.l),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text('Repeat', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: Gaps.s),
          for (final (label, rule) in options)
            ListTile(
              title: Text(label),
              trailing:
                  widget.current == rule ? const Icon(AppIcons.check) : null,
              selected: widget.current == rule,
              onTap: () => _choose(rule),
            ),
          const SizedBox(height: Gaps.m),
          Caps('Or on these days',
              style: Theme.of(context).textTheme.labelMedium),
          const SizedBox(height: Gaps.s),
          Wrap(
            spacing: Gaps.s,
            runSpacing: Gaps.xs,
            children: [
              for (final (i, name) in _letters.indexed)
                FilterChip(
                  label: Text(name),
                  showCheckmark: false,
                  selected: _days.contains(i + 1),
                  onSelected: (on) => _toggle(i + 1, on),
                ),
            ],
          ),
          const SizedBox(height: Gaps.l),
          FilledButton(
            onPressed:
                _days.isEmpty ? null : () => _choose(Recurrence.weekly(_days)),
            child: const Text('Use these days'),
          ),
        ],
      ),
    );
  }
}

/// Reminders for a day without a time come at 9 in the morning.
String allDayReminderLabel(int minutes) =>
    minutes < 24 * 60 ? 'On the day' : reminderLabel(minutes);

const _timedReminders = [0, 5, 10, 15, 30, 60, 120, 24 * 60, 48 * 60];
const _allDayReminders = [0, 24 * 60, 48 * 60, 7 * 24 * 60];

/// Lets the user choose one or more moments to be reminded. Returns null if
/// nothing was changed. What was ticked counts, however the sheet is closed.
Future<Set<int>?> showReminderSheet(
  BuildContext context, {
  required Set<int> current,
  required bool allDay,
}) async {
  Set<int>? choice;
  await showSheet<void>(
    context,
    builder: (_) => _ReminderSheet(
        current: current, allDay: allDay, onChanged: (set) => choice = set),
  );
  return choice;
}

class _ReminderSheet extends StatefulWidget {
  const _ReminderSheet({
    required this.current,
    required this.allDay,
    required this.onChanged,
  });

  final Set<int> current;
  final bool allDay;
  final ValueChanged<Set<int>> onChanged;

  @override
  State<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends State<_ReminderSheet> {
  late final Set<int> _chosen = {
    for (final m in widget.current) widget.allDay && m < 24 * 60 ? 0 : m,
  };

  void _toggle(int minutes, bool isOn) {
    setState(() => isOn ? _chosen.add(minutes) : _chosen.remove(minutes));
    widget.onChanged({..._chosen});
  }

  @override
  Widget build(BuildContext context) {
    final options = {
      ...widget.allDay ? _allDayReminders : _timedReminders,
      ...widget.current.where((m) => !widget.allDay || m >= 24 * 60),
    }.toList()
      ..sort();
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gaps.l),
          child:
              Text('Remind me', style: Theme.of(context).textTheme.titleLarge),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            children: [
              for (final m in options)
                CheckboxListTile(
                  title: Text(widget.allDay
                      ? allDayReminderLabel(m)
                      : reminderLabel(m)),
                  value: _chosen.contains(m),
                  onChanged: (on) => _toggle(m, on!),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(Gaps.l),
          child: FilledButton(
            onPressed: () => closePage(context),
            child: Text(_chosen.isEmpty ? 'No reminder' : 'Done'),
          ),
        ),
      ],
    );
  }
}
