import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';

import '../../../core/providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../capture/presentation/capture_sheet.dart';
import '../../capture/presentation/waiting_card.dart';
import '../../items/domain/item_service.dart';
import '../../items/domain/item_time.dart';
import '../../items/presentation/item_actions.dart';
import '../../items/presentation/item_tile.dart';
import '../../reminders/presentation/alert_status.dart';
import '../domain/agenda.dart';
import 'date_card.dart';
import 'home_cards.dart';

final _completedOnProvider = StreamProvider.autoDispose
    .family<Set<String>, int>((ref, day) =>
        ref.watch(databaseProvider).itemDao.watchCompletedOn(day));

/// The day that Home shows. Null means today, also after midnight.
final chosenDayProvider = StateProvider<DateTime?>((ref) => null);

/// The day at a glance: how much there is, what is urgent, and the list.
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen>
    with SingleTickerProviderStateMixin {
  /// The cards appear one after the other when the app opens.
  late final _entrance = AnimationController(
      vsync: this, duration: const Duration(milliseconds: 600));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _entrance.value = 1;
    } else if (_entrance.isDismissed) {
      _entrance.forward();
    }
  }

  @override
  void dispose() {
    _entrance.dispose();
    super.dispose();
  }

  Widget _enter(int step, Widget child) {
    final progress = _entrance.drive(CurveTween(
        curve: Interval(step * .15, step * .15 + .4, curve: Curves.easeOut)));
    return FadeTransition(
      opacity: progress,
      child: AnimatedBuilder(
        animation: progress,
        builder: (_, child) => Transform.translate(
            offset: Offset(0, 10 * (1 - progress.value)), child: child),
        child: child,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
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
        toolbarHeight: 72,
        title: FittedBox(
          fit: BoxFit.scaleDown,
          alignment: Alignment.centerLeft,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(greeting(now.hour, name)),
              Caps(DateFormat('EEEE, d MMMM').format(now),
                  style: Theme.of(context).textTheme.labelMedium),
            ],
          ),
        ),
        actions: [
          IconAction(
            'New task',
            AppIcons.add,
            isFramed: true,
            onPressed: () => context.push(Uri(path: '/new', queryParameters: {
              'type': 'task',
              if (!isToday) 'day': DateFormat('yyyy-MM-dd').format(day),
            }).toString()),
          ),
          IconAction(
            'Search',
            AppIcons.search,
            isFramed: true,
            onPressed: () => context.push('/search'),
          ),
          const SizedBox(width: Gaps.m),
        ],
      ),
      body: Live(
        ref.watch(itemsProvider),
        builder: (items) {
          Agenda on(DateTime day) => Agenda.of(
                items,
                day: day,
                now: now,
                completed: ref
                        .watch(_completedOnProvider(dayNumber(day)))
                        .valueOrNull ??
                    const {},
              );
          final today = on(dayOf(now));
          final agenda = isToday ? today : on(day);
          return PageList(
            bottom: Gaps.message,
            children: [
              const SizedBox(height: Gaps.xs),
              _enter(
                0,
                DayCounts(
                  pending: agenda.pendingCount,
                  done: agenda.done.length,
                  overdue: today.late.length,
                ),
              ),
              const SizedBox(height: Gaps.s),
              _enter(
                1,
                UrgentAndSpeak(
                  urgent: urgentOf(items, today: today, now: now),
                  now: now,
                  onSpeak: () => showCaptureSheet(context),
                ),
              ),
              const SizedBox(height: Gaps.s),
              _enter(
                2,
                DateCard(selected: day, today: dayOf(now), onSelected: choose),
              ),
              _enter(
                3,
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (isToday) ...[
                      const AlertProblemCard(),
                      const WaitingCard(),
                    ],
                    ..._sections(agenda, isToday: isToday),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  List<Widget> _sections(Agenda agenda, {required bool isToday}) {
    if (agenda.isEmpty) {
      return [
        const SizedBox(height: Gaps.l),
        Notice(
          icon: AppIcons.sun,
          title: isToday ? 'Nothing planned today' : 'Nothing planned',
          text: 'Tap the orb and say what you want to remember.',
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
        // Not "Overdue": that counter also has what became late today.
        SectionTitle(
          'Earlier days',
          icon: AppIcons.late,
          count: agenda.overdue.length,
          trailing: movable.isEmpty
              ? null
              : TextButton(
                  onPressed: () =>
                      moveItems(context, ref, movable, DateTime.now()),
                  child: const Text('Move to today'),
                ),
        ),
        CardStack(children: [
          for (final e in agenda.overdue)
            ItemTile(e.item,
                key: ValueKey(e.item.id), day: e.time, isLate: true),
        ]),
      ],
      if (agenda.open.isNotEmpty) ...[
        SectionTitle('Scheduled',
            icon: AppIcons.clock, count: agenda.open.length),
        CardStack(children: [
          for (final e in agenda.open)
            ItemTile(e.item,
                key: ValueKey(e.item.id),
                day: e.time,
                isLate: e.isLate,
                showDay: false),
        ]),
      ],
      if (agenda.undated.isNotEmpty) ...[
        SectionTitle('Anytime',
            icon: AppIcons.task, count: agenda.undated.length),
        CardStack(children: [
          for (final e in agenda.undated)
            ItemTile(e.item, key: ValueKey(e.item.id)),
        ]),
      ],
      if (agenda.done.isNotEmpty) ...[
        SectionTitle('Done', icon: AppIcons.done, count: agenda.done.length),
        CardStack(children: [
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
