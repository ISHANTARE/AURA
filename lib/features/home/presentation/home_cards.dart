import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/layout.dart';
import '../../../core/widgets/orb.dart';
import '../domain/agenda.dart';

/// The day in three numbers.
class DayCounts extends StatelessWidget {
  const DayCounts({
    super.key,
    required this.pending,
    required this.done,
    required this.overdue,
  });

  final int pending;
  final int done;
  final int overdue;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final isLarge = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    final counts = [
      for (final (icon, count, name, color) in [
        (AppIcons.clock, pending, 'Pending', colors.primary),
        (AppIcons.done, done, 'Done', StatusColors.of(context).success),
        (
          AppIcons.late,
          overdue,
          'Overdue',
          overdue > 0 ? colors.error : colors.onSurfaceVariant,
        ),
      ])
        MergeSemantics(
          child: Flex(
            direction: isLarge ? Axis.horizontal : Axis.vertical,
            spacing: isLarge ? Gaps.m : Gaps.xs,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(icon, size: 16, color: color),
                  Text('$count',
                      style: Theme.of(context)
                          .textTheme
                          .headlineSmall
                          ?.copyWith(fontSize: 20, color: color)),
                ],
              ),
              Caps(name,
                  style: Theme.of(context)
                      .textTheme
                      .labelMedium
                      ?.copyWith(letterSpacing: .8)),
            ],
          ),
        ),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(Gaps.m),
        // Large text needs a line for each.
        child: isLarge
            ? Column(children: counts)
            : IntrinsicHeight(
                child: Row(
                  children: [
                    for (final (i, count) in counts.indexed) ...[
                      if (i > 0) const VerticalDivider(),
                      Expanded(child: count),
                    ],
                  ],
                ),
              ),
      ),
    );
  }
}

/// What should not wait, beside the orb to speak.
class UrgentAndSpeak extends StatelessWidget {
  const UrgentAndSpeak({
    super.key,
    required this.urgent,
    required this.now,
    required this.onSpeak,
  });

  final List<AgendaEntry> urgent;
  final DateTime now;
  final VoidCallback onSpeak;

  @override
  Widget build(BuildContext context) {
    final cards = [
      _UrgentCard(urgent, now: now),
      _SpeakCard(onTap: onSpeak),
    ];
    if (MediaQuery.textScalerOf(context).scale(1) > 1.3) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: Gaps.s,
        // The orb stays on the first screen.
        children: cards.reversed.toList(),
      );
    }
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: 148),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: Gaps.s,
          children: [
            Expanded(flex: 58, child: cards.first),
            Expanded(flex: 42, child: cards.last),
          ],
        ),
      ),
    );
  }
}

class _UrgentCard extends StatefulWidget {
  const _UrgentCard(this.entries, {required this.now});

  final List<AgendaEntry> entries;
  final DateTime now;

  @override
  State<_UrgentCard> createState() => _UrgentCardState();
}

class _UrgentCardState extends State<_UrgentCard> {
  static const _few = 2;
  bool _showsAll = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final entries = widget.entries;
    final rest = entries.length - _few;
    return Card(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            onTap:
                rest > 0 ? () => setState(() => _showsAll = !_showsAll) : null,
            child: Container(
              constraints: BoxConstraints(minHeight: rest > 0 ? 48 : 40),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(
                  horizontal: Gaps.m, vertical: Gaps.s),
              child: SpreadLine(
                start: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(radius: 3.5, backgroundColor: colors.error),
                    const SizedBox(width: Gaps.s),
                    Semantics(
                      header: true,
                      child: Caps('Urgent', style: theme.textTheme.labelMedium),
                    ),
                  ],
                ),
                end: rest > 0
                    ? Text(_showsAll ? 'Fewer' : '$rest more',
                        style: theme.textTheme.labelSmall
                            ?.copyWith(color: colors.primary))
                    : null,
              ),
            ),
          ),
          const Divider(),
          if (entries.isEmpty)
            Padding(
              padding: const EdgeInsets.all(Gaps.m),
              child: Text(
                'Nothing urgent.\nGood work.',
                style: theme.textTheme.bodySmall
                    ?.copyWith(fontStyle: FontStyle.italic),
              ),
            )
          else ...[
            for (final entry in _showsAll ? entries : entries.take(_few))
              _row(context, entry),
            const SizedBox(height: Gaps.xs),
          ],
        ],
      ),
    );
  }

  Widget _row(BuildContext context, AgendaEntry entry) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final time = entry.time;
    final when = time == null
        ? 'No date'
        : context.timeText
            .dayAndTime(time, now: widget.now, allDay: entry.item.isAllDay);
    return InkWell(
      onTap: () => context.push('/item/${entry.item.id}'),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: Gaps.m, vertical: 5),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(
                left: BorderSide(
                  width: 3,
                  color: entry.isLate
                      ? colors.error
                      : StatusColors.of(context).warning,
                ),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.only(left: Gaps.s),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(entry.item.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style:
                          theme.textTheme.titleSmall?.copyWith(fontSize: 13)),
                  Text(entry.isLate ? 'Late · $when' : when,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                          color: entry.isLate ? colors.error : null)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SpeakCard extends StatelessWidget {
  const _SpeakCard({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        child: MergeSemantics(
          child: Semantics(
            button: true,
            label: 'Tell AURA',
            child: Tooltip(
              message: 'Tell AURA',
              excludeFromSemantics: true,
              child: InkWell(
                onTap: onTap,
                child: Padding(
                  padding: const EdgeInsets.all(Gaps.m),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const ExcludeSemantics(
                          child: Breathing(child: Orb(size: 68))),
                      const SizedBox(height: Gaps.m),
                      Text('Tap to capture',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.labelSmall),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
}
