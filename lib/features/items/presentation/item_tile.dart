import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../database/app_database.dart';
import '../domain/item_time.dart';
import 'item_actions.dart';
import 'item_look.dart';

/// One item in a list. Tap to open, hold for more.
class ItemTile extends ConsumerWidget {
  const ItemTile(
    this.item, {
    super.key,
    this.day,
    this.isDone,
    this.isLate = false,
    this.showDay = true,
    this.showWorkspace = true,
  });

  final Item item;

  /// The occurrence this row stands for, if the item repeats.
  final DateTime? day;

  /// Whether that occurrence is done. By default, whether the item is.
  final bool? isDone;
  final bool isLate;

  /// Off in a list of one day, where only the time is of interest.
  final bool showDay;
  final bool showWorkspace;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final done = isDone ?? item.isDone;
    // Doing a day in the future would leave out the days before it. Without a
    // day, the row stands for the next one, which is done when its day comes.
    final today = dayOf(ref.watch(nowProvider));
    final next = item.storedTime ?? today;
    final latest = day == null || next.isBefore(today) ? today : next;
    final isTooEarly =
        !done && item.isRecurring && dayOf(day ?? next).isAfter(dayOf(latest));
    final type = item.type;
    final workspace = showWorkspace
        ? ref.watch(workspaceByIdProvider(item.workspaceId))
        : null;
    final details = [
      if (item.isSubtask) 'Step',
      if (_time(context, ref) case final time?) time,
      if (item.location case final place? when place.isNotEmpty) place,
      if (workspace != null) workspace.name,
    ].join(' · ');
    final isImportant =
        !done && ItemPriority.parse(item.priority) == ItemPriority.high;

    return InkWell(
      // A step is seen and changed in its task.
      onTap: () => context.push('/item/${item.parentId ?? item.id}'),
      onLongPress: () => showItemMenu(context, ref, item),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 60),
        child: Row(
          children: [
            if (type == ItemType.task)
              Checkbox(
                value: done,
                shape: const CircleBorder(),
                semanticLabel: 'Done: ${item.title}',
                onChanged: isTooEarly
                    ? null
                    : (_) =>
                        toggleDone(context, ref, item, isDone: done, day: day),
              )
            else
              SizedBox.square(
                dimension: 48,
                child: Icon(type.icon, color: colors.onSurfaceVariant),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      item.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyLarge?.copyWith(
                        height: 1.3,
                        color: done ? colors.onSurfaceVariant : null,
                        decoration: done ? TextDecoration.lineThrough : null,
                      ),
                    ),
                    if (details.isNotEmpty)
                      Text(
                        details,
                        semanticsLabel:
                            isLate && !done ? 'Late: $details' : null,
                        // Large text would lose the hour.
                        maxLines:
                            MediaQuery.textScalerOf(context).scale(1) > 1.2
                                ? 2
                                : 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                            color: isLate && !done ? colors.error : null),
                      ),
                  ],
                ),
              ),
            ),
            if (item.isRecurring)
              Icon(Icons.repeat,
                  size: 18,
                  color: colors.onSurfaceVariant,
                  semanticLabel: 'Repeats'),
            if (isImportant)
              Padding(
                padding: const EdgeInsets.only(left: Gaps.s),
                child: Icon(Icons.flag,
                    size: 18,
                    color: StatusColors.of(context).warning,
                    semanticLabel: 'Important'),
              ),
            const SizedBox(width: Gaps.l),
          ],
        ),
      ),
    );
  }

  String? _time(BuildContext context, WidgetRef ref) {
    final text = context.timeText;
    if (showDay) {
      final now = ref.watch(nowProvider);
      final label = whenLabel(item, now: now, text: text);
      final next = item.timeAt(now);
      if (label == null || next == null || !item.isRecurring || item.isDone) {
        return label;
      }
      return day == null
          ? '$label · next: ${text.day(next, now: now)}'
          : '$label · ${text.day(day!, now: now)}';
    }
    final time = day ?? item.storedTime;
    if (time == null || item.isAllDay) return null;
    final end = item.storedEnd;
    final start = item.storedTime;
    if (end == null || start == null) return text.time(time);
    final length = end.difference(start);
    final until = time.add(length);
    // From a backup, or made by an older version.
    final lastDay = length > const Duration(days: 1)
        ? '${text.day(until, now: ref.watch(nowProvider))}, '
        : '';
    return '${text.time(time)} – $lastDay${text.time(until)}';
  }
}
