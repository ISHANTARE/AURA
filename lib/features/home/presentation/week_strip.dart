import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/layout.dart';

/// Chooses a day: seven days to tap, arrows for the weeks, and a calendar.
class WeekStrip extends StatelessWidget {
  const WeekStrip({
    super.key,
    required this.selected,
    required this.today,
    required this.hasItems,
    required this.onSelected,
  });

  final DateTime selected;
  final DateTime today;
  final bool Function(DateTime day) hasItems;
  final ValueChanged<DateTime> onSelected;

  DateTime _plus(DateTime day, int days) =>
      DateTime(day.year, day.month, day.day + days);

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
    final monday = _plus(selected, 1 - selected.weekday);
    final title = selected == today
        ? 'Today, ${DateFormat('d MMMM').format(selected)}'
        : DateFormat(
                selected.year == today.year ? 'EEE, d MMM' : 'EEE, d MMM yyyy')
            .format(selected);
    return Column(
      children: [
        SpreadLine(
          start: TextButton.icon(
            onPressed: () => _pick(context),
            style: TextButton.styleFrom(
              foregroundColor: theme.colorScheme.onSurface,
              padding: const EdgeInsets.symmetric(horizontal: Gaps.xs),
            ),
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.expand_more, size: 20),
            label: Text(title),
          ),
          end: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected != today)
                TextButton(
                    onPressed: () => onSelected(today),
                    child: const Text('Today')),
              IconButton(
                tooltip: 'A week earlier',
                icon: const Icon(Icons.chevron_left),
                onPressed: () => onSelected(_plus(selected, -7)),
              ),
              IconButton(
                tooltip: 'A week later',
                icon: const Icon(Icons.chevron_right),
                onPressed: () => onSelected(_plus(selected, 7)),
              ),
            ],
          ),
        ),
        Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(child: _day(context, _plus(monday, i))),
          ],
        ),
      ],
    );
  }

  Widget _day(BuildContext context, DateTime day) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isSelected = day == selected;
    final hasDot = hasItems(day);
    final foreground = isSelected
        ? colors.onPrimaryContainer
        : day == today
            ? colors.primary
            : colors.onSurface;
    return Semantics(
      button: true,
      selected: isSelected,
      label: '${DateFormat('EEEE, d MMMM').format(day)}'
          '${hasDot ? ', has items' : ''}',
      excludeSemantics: true,
      onTap: () => onSelected(day),
      child: InkWell(
        onTap: () => onSelected(day),
        borderRadius: BorderRadius.circular(14),
        child: Ink(
          decoration: BoxDecoration(
            color: isSelected ? colors.primaryContainer : null,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: Gaps.s),
            child: Column(
              children: [
                // A seventh of a narrow screen has no room for larger names.
                MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.5,
                  child: Text(DateFormat('E').format(day),
                      maxLines: 1, style: theme.textTheme.labelSmall),
                ),
                const SizedBox(height: Gaps.xs),
                Text('${day.day}',
                    style: theme.textTheme.titleMedium
                        ?.copyWith(color: foreground)),
                const SizedBox(height: Gaps.xs),
                CircleAvatar(
                  radius: 2.5,
                  backgroundColor: hasDot ? colors.primary : Colors.transparent,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
