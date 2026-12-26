import '../../../database/app_database.dart';
import '../../items/domain/item_time.dart';

/// An item as it appears on one day.
class AgendaEntry {
  const AgendaEntry(this.item, this.time, {this.isLate = false});

  final Item item;

  /// The occurrence this is about. Null for an item without a date.
  final DateTime? time;
  final bool isLate;
}

/// What one day looks like. A pure function of the items and the time.
class Agenda {
  const Agenda._({
    required this.overdue,
    required this.open,
    required this.undated,
    required this.done,
  });

  factory Agenda.of(
    List<Item> items, {
    required DateTime day,
    required DateTime now,
    Set<String> completed = const {},
  }) {
    final isToday = dayOf(day) == dayOf(now);
    final overdue = <AgendaEntry>[];
    final open = <AgendaEntry>[];
    final undated = <AgendaEntry>[];
    final done = <AgendaEntry>[];

    for (final item in items) {
      if (item.isSubtask ||
          (item.type != ItemType.task && item.type != ItemType.event)) {
        continue;
      }
      if (completed.contains(item.id)) {
        final time = item.storedTime ?? day;
        done.add(AgendaEntry(item,
            DateTime(day.year, day.month, day.day, time.hour, time.minute)));
      }
      final time = item.timeOn(day);
      if (item.isDone) {
        final changed = DateTime.fromMillisecondsSinceEpoch(item.updatedAt);
        final wasUndatedToday =
            item.storedTime == null && isToday && dayOf(changed) == dayOf(now);
        if (time != null || wasUndatedToday) done.add(AgendaEntry(item, time));
        continue;
      }
      if (!item.isOpen) continue;
      if (item.storedTime == null) {
        if (isToday) undated.add(AgendaEntry(item, null));
      } else if (time != null) {
        if (completed.contains(item.id)) continue;
        open.add(
            AgendaEntry(item, time, isLate: isToday && item.isOverdueAt(now)));
      } else if (isToday && item.isOverdueAt(now)) {
        overdue.add(AgendaEntry(item, item.timeAt(now), isLate: true));
      }
    }

    int byTime(AgendaEntry a, AgendaEntry b) {
      if (a.item.isAllDay != b.item.isAllDay) return a.item.isAllDay ? -1 : 1;
      return a.time!.compareTo(b.time!);
    }

    int byPriority(AgendaEntry a, AgendaEntry b) {
      final order = ItemPriority.parse(a.item.priority)
          .index
          .compareTo(ItemPriority.parse(b.item.priority).index);
      return order != 0 ? order : b.item.createdAt.compareTo(a.item.createdAt);
    }

    return Agenda._(
      overdue: overdue..sort((a, b) => a.time!.compareTo(b.time!)),
      open: open..sort(byTime),
      undated: undated..sort(byPriority),
      done: done,
    );
  }

  /// Tasks from before today that are still open.
  final List<AgendaEntry> overdue;
  final List<AgendaEntry> open;
  final List<AgendaEntry> undated;
  final List<AgendaEntry> done;

  bool get isEmpty =>
      overdue.isEmpty && open.isEmpty && undated.isEmpty && done.isEmpty;

  int get doneCount => done.length;

  /// Items without a date do not count: they belong to no day.
  int get total => open.length + done.length;
}
