import 'package:flutter/material.dart';

import '../../../core/theme/app_theme.dart';
import '../domain/recurrence.dart';
import 'item_look.dart';

/// Null as [recurrence] means "never".
typedef RepeatChoice = ({Recurrence? recurrence});

/// Lets the user choose how often an item repeats. [day] is the day it is on.
Future<RepeatChoice?> showRepeatSheet(
  BuildContext context, {
  required Recurrence? current,
  required DateTime day,
}) =>
    showModalBottomSheet<RepeatChoice>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _RepeatSheet(current: current, day: day),
    );

class _RepeatSheet extends StatefulWidget {
  const _RepeatSheet({required this.current, required this.day});

  final Recurrence? current;
  final DateTime day;

  @override
  State<_RepeatSheet> createState() => _RepeatSheetState();
}

class _RepeatSheetState extends State<_RepeatSheet> {
  static const _letters = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

  late final Set<int> _days = {...?widget.current?.weekdays};

  void _choose(Recurrence? rule) =>
      Navigator.pop<RepeatChoice>(context, (recurrence: rule));

  @override
  Widget build(BuildContext context) {
    final options = <(String, Recurrence?)>[
      ('Never', null),
      ('Every day', Recurrence.daily),
      ('Weekdays', Recurrence.weekly([1, 2, 3, 4, 5])),
      (
        'Every month on day ${widget.day.day}',
        Recurrence.monthly(widget.day.day)
      ),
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
              trailing: widget.current == rule ? const Icon(Icons.check) : null,
              selected: widget.current == rule,
              onTap: () => _choose(rule),
            ),
          const SizedBox(height: Gaps.m),
          Text('Or on these days',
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
                  onSelected: (on) => setState(
                      () => on ? _days.add(i + 1) : _days.remove(i + 1)),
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

/// Lets the user choose one or more moments to be reminded.
Future<Set<int>?> showReminderSheet(
  BuildContext context, {
  required Set<int> current,
  required bool allDay,
}) =>
    showModalBottomSheet<Set<int>>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => _ReminderSheet(current: current, allDay: allDay),
    );

class _ReminderSheet extends StatefulWidget {
  const _ReminderSheet({required this.current, required this.allDay});

  final Set<int> current;
  final bool allDay;

  @override
  State<_ReminderSheet> createState() => _ReminderSheetState();
}

class _ReminderSheetState extends State<_ReminderSheet> {
  late final Set<int> _chosen = {
    for (final m in widget.current) widget.allDay && m < 24 * 60 ? 0 : m,
  };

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
                  onChanged: (on) =>
                      setState(() => on! ? _chosen.add(m) : _chosen.remove(m)),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.all(Gaps.l),
          child: FilledButton(
            onPressed: () => Navigator.pop(context, _chosen),
            child: Text(_chosen.isEmpty ? 'No reminder' : 'Done'),
          ),
        ),
      ],
    );
  }
}
