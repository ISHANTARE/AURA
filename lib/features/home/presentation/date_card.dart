import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/layout.dart';

/// Chooses the day: one back, one on, or any in a calendar.
class DateCard extends StatelessWidget {
  const DateCard({
    super.key,
    required this.selected,
    required this.today,
    required this.onSelected,
  });

  final DateTime selected;
  final DateTime today;
  final ValueChanged<DateTime> onSelected;

  void _move(int days) =>
      onSelected(DateTime(selected.year, selected.month, selected.day + days));

  Future<void> _pick(BuildContext context) async {
    final day = await showDatePicker(
      context: context,
      initialDate: selected,
      firstDate: DateTime(2020),
      lastDate: DateTime(today.year + 20, 12, 31),
    );
    if (day != null) onSelected(day);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isToday = selected == today;
    final isLarge = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final date = DateFormat(
            selected.year == today.year ? 'EEE, d MMM' : 'EEE, d MMM yyyy')
        .format(selected);
    final color = isToday ? colors.primary : colors.onSurface;
    return Card(
      child: Row(
        children: [
          IconAction('The day before', AppIcons.previous,
              onPressed: () => _move(-1)),
          Expanded(
            // With large text, the way back to today gets a line of its own.
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                TextButton(
                  onPressed: () => _pick(context),
                  style: TextButton.styleFrom(
                      foregroundColor: color,
                      padding: const EdgeInsets.symmetric(horizontal: Gaps.s)),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (!isLarge) ...[
                        const Icon(AppIcons.calendar, size: 16),
                        const SizedBox(width: Gaps.s),
                      ],
                      Flexible(
                          child: Text(isToday ? 'Today · $date' : date,
                              style: theme.textTheme.titleSmall
                                  ?.copyWith(color: color))),
                      const SizedBox(width: Gaps.xs),
                      const Icon(AppIcons.choose, size: 16),
                    ],
                  ),
                ),
                if (!isToday)
                  TextButton(
                      onPressed: () => onSelected(today),
                      style: TextButton.styleFrom(
                          padding:
                              const EdgeInsets.symmetric(horizontal: Gaps.s)),
                      child: const Text('Today')),
              ],
            ),
          ),
          IconAction('The day after', AppIcons.next, onPressed: () => _move(1)),
        ],
      ),
    );
  }
}
