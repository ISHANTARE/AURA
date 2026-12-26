import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../database/app_database.dart';
import '../../items/domain/item_time.dart';
import '../../items/presentation/item_actions.dart';
import '../../reminders/presentation/alert_status.dart';

class AlarmsScreen extends ConsumerWidget {
  const AlarmsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void add() => context.push('/new?type=alarm');
    return Scaffold(
      appBar: AppBar(
        titleSpacing: Gaps.l,
        title: const Caps('Alarms'),
      ),
      body: Live(ref.watch(itemsProvider), builder: (items) {
        final alarms = items.where((i) => i.type == ItemType.alarm).toList()
          ..sort((a, b) => _clock(a).compareTo(_clock(b)));
        if (alarms.isEmpty) {
          return Notice(
            icon: AppIcons.alarm,
            title: 'No alarms',
            text: 'Say “Wake me up at 7”, or set one by hand.',
            action:
                OutlinedButton(onPressed: add, child: const Text('New alarm')),
          );
        }
        return PageList(
          bottom: Gaps.fab,
          children: [
            const AlertProblemCard(),
            for (final alarm in alarms)
              Padding(
                padding: const EdgeInsets.only(top: Gaps.m),
                child: _AlarmCard(alarm, key: ValueKey(alarm.id)),
              ),
          ],
        );
      }),
    );
  }

  static int _clock(Item alarm) {
    final time = alarm.storedTime;
    return time == null ? 0 : time.hour * 60 + time.minute;
  }
}

class _AlarmCard extends ConsumerWidget {
  const _AlarmCard(this.alarm, {super.key});

  final Item alarm;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider);
    final theme = Theme.of(context);
    final quiet = theme.colorScheme.onSurfaceVariant;
    final time = alarm.storedTime;
    final next = alarm.nextRing(now);
    final isOn = next != null;
    final rule = alarm.recurrence;
    // The time should stay on one line.
    final isNarrow = MediaQuery.sizeOf(context).width /
            MediaQuery.textScalerOf(context).scale(1) <
        330;
    return Card(
      child: InkWell(
        onTap: () => context.push('/item/${alarm.id}'),
        onLongPress: () => showItemMenu(context, ref, alarm),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(Gaps.l, Gaps.m, Gaps.m, Gaps.m),
          child: Row(
            children: [
              if (!isNarrow) ...[
                TintedIcon(
                  isOn ? AppIcons.alarm : AppIcons.alarmOff,
                  color: isOn ? theme.colorScheme.primary : quiet,
                  size: 52,
                  isRound: true,
                ),
                const SizedBox(width: Gaps.l),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      time == null ? '--:--' : context.timeText.time(time),
                      style: theme.textTheme.displaySmall
                          ?.copyWith(color: isOn ? null : quiet),
                    ),
                    const SizedBox(height: Gaps.xs),
                    Text(alarm.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium
                            ?.copyWith(color: isOn ? null : quiet)),
                    Text(
                      [
                        if (rule != null)
                          rule.label
                        else if (next != null)
                          context.timeText.day(next, now: now),
                        next == null ? 'Off' : 'in ${duration(next, now)}',
                      ].join(' · '),
                      style: theme.textTheme.bodySmall,
                    ),
                  ],
                ),
              ),
              Semantics(
                label: 'Alarm ${alarm.title}',
                child: Switch(
                  value: isOn,
                  onChanged: time == null
                      ? null
                      : (on) => attempt(
                          context,
                          () => ref
                              .read(itemServiceProvider)
                              .setAlarmOn(alarm.id, on: on)),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "7 h 20 min", "36 h", "3 days".
String duration(DateTime until, DateTime now) {
  final minutes = (until.difference(now).inSeconds / 60).ceil();
  if (minutes < 60) return '$minutes min';
  if (minutes < 24 * 60) {
    final rest = minutes % 60;
    return rest == 0 ? '${minutes ~/ 60} h' : '${minutes ~/ 60} h $rest min';
  }
  if (minutes < 48 * 60) return '${minutes ~/ 60} h';
  final days = DateTime.utc(until.year, until.month, until.day)
      .difference(DateTime.utc(now.year, now.month, now.day))
      .inDays;
  return '$days days';
}
