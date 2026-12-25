import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../capture/presentation/waiting_card.dart';
import '../../items/domain/item_service.dart';
import '../../items/domain/item_time.dart';
import '../../items/presentation/item_actions.dart';
import '../../items/presentation/item_tile.dart';
import '../../reminders/presentation/alert_status.dart';
import '../domain/agenda.dart';
import 'week_strip.dart';

final _completedOnProvider = StreamProvider.autoDispose
    .family<Set<String>, int>((ref, day) =>
        ref.watch(databaseProvider).itemDao.watchCompletedOn(day));

/// The day that Home shows. Null means today, also after midnight.
final chosenDayProvider = StateProvider<DateTime?>((ref) => null);

/// The day: what is overdue, planned, waiting and done.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final now = ref.watch(nowProvider);
    void choose(DateTime? day) => ref.read(chosenDayProvider.notifier).state =
        day == null || dayOf(day) == dayOf(now) ? null : dayOf(day);
    // At midnight a chosen "tomorrow" becomes today.
    ref.listen(nowProvider, (_, now) {
      if (ref.read(chosenDayProvider) == dayOf(now)) choose(null);
    });
    final chosen = ref.watch(chosenDayProvider);
    final isToday = chosen == null;
    final day = chosen ?? dayOf(now);
    final name = ref.watch(settingsProvider).userName;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: Gaps.l,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Text(greeting(now.hour, name)),
        ),
        actions: [
          IconButton(
            tooltip: 'New task',
            icon: const Icon(Icons.add),
            onPressed: () => context.push(Uri(path: '/new', queryParameters: {
              'type': 'task',
              if (!isToday) 'day': DateFormat('yyyy-MM-dd').format(day),
            }).toString()),
          ),
          IconButton(
            tooltip: 'Search',
            icon: const Icon(Icons.search),
            onPressed: () => context.push('/search'),
          ),
          IconButton(
            tooltip: 'Settings',
            icon: const Icon(Icons.settings_outlined),
            onPressed: () => context.push('/settings'),
          ),
        ],
      ),
      body: Live(
        ref.watch(itemsProvider),
        builder: (items) {
          final agenda = Agenda.of(
            items,
            day: day,
            now: now,
            completed:
                ref.watch(_completedOnProvider(dayNumber(day))).valueOrNull ??
                    const {},
          );
          return PageList(
            bottom: Gaps.fab,
            children: [
              WeekStrip(
                selected: day,
                today: dayOf(now),
                hasItems: (d) => items.any((i) =>
                    i.isOpen &&
                    !i.isSubtask &&
                    (i.type == ItemType.task || i.type == ItemType.event) &&
                    i.timeOn(d) != null),
                onSelected: choose,
              ),
              if (isToday) ...[
                const AlertProblemCard(),
                const WaitingCard(),
              ],
              ..._sections(context, ref, agenda, isToday: isToday),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _sections(BuildContext context, WidgetRef ref, Agenda agenda,
      {required bool isToday}) {
    if (agenda.isEmpty) {
      return [
        const SizedBox(height: Gaps.xxl),
        Notice(
          icon: Icons.wb_sunny_outlined,
          title: isToday ? 'Nothing planned today' : 'Nothing planned',
          text: 'Tap the microphone and say what you want to remember.',
        ),
      ];
    }
    // Moving a repeating task would change its days, so it is not offered.
    final movable = [
      for (final e in agenda.overdue)
        if (e.item.recurrence == null) e.item.id,
    ];
    return [
      if (agenda.overdue.isNotEmpty) ...[
        SectionTitle(
          'Overdue',
          trailing: movable.isEmpty
              ? null
              : TextButton(
                  onPressed: () =>
                      moveItems(context, ref, movable, DateTime.now()),
                  child: const Text('Move to today'),
                ),
        ),
        CardGroup(children: [
          for (final e in agenda.overdue)
            ItemTile(e.item,
                key: ValueKey(e.item.id), day: e.time, isLate: true),
        ]),
      ],
      if (agenda.total > 0)
        SectionTitle(
          isToday ? 'Today' : 'Planned',
          trailing: Padding(
            padding: const EdgeInsets.only(right: Gaps.xs),
            child: Text('${agenda.doneCount} of ${agenda.total} done',
                style: Theme.of(context).textTheme.labelSmall),
          ),
        ),
      if (agenda.open.isNotEmpty)
        CardGroup(children: [
          for (final e in agenda.open)
            ItemTile(e.item,
                key: ValueKey(e.item.id),
                day: e.time,
                isLate: e.isLate,
                showDay: false),
        ])
      else if (agenda.total > 0)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(Gaps.l),
            child: Text('All done.',
                style: Theme.of(context).textTheme.bodyMedium),
          ),
        ),
      if (agenda.undated.isNotEmpty) ...[
        const SectionTitle('Without a date'),
        CardGroup(children: [
          for (final e in agenda.undated)
            ItemTile(e.item, key: ValueKey(e.item.id)),
        ]),
      ],
      if (agenda.done.isNotEmpty) ...[
        const SectionTitle('Done'),
        CardGroup(children: [
          for (final e in agenda.done)
            ItemTile(e.item,
                key: ValueKey('done ${e.item.id}'),
                day: e.time,
                isDone: true,
                showDay: false),
        ]),
      ],
    ];
  }
}

/// "Good morning, Asha", or without the name if none is known. A long name
/// gets a short greeting.
String greeting(int hour, String name) {
  final first = name.trim().split(RegExp(r'\s+')).first;
  final part = hour < 5 || hour >= 17
      ? 'Good evening'
      : hour < 12
          ? 'Good morning'
          : 'Good afternoon';
  if (first.isEmpty) return part;
  return first.length > 12 ? 'Hi, $first' : '$part, $first';
}
