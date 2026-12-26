import 'package:aura/features/home/domain/agenda.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../helpers/items.dart';

void main() {
  /// Thursday, noon.
  final now = DateTime(2026, 12, 24, 12);
  final today = DateTime(2026, 12, 24);
  final tomorrow = DateTime(2026, 12, 25);
  final yesterday = DateTime(2026, 12, 23);

  List<String> ids(List<AgendaEntry> entries) =>
      [for (final e in entries) e.item.id];

  test('sorts a day by time, with items for the whole day first', () {
    final agenda = Agenda.of([
      makeItem(id: 'late', time: DateTime(2026, 12, 24, 18)),
      makeItem(id: 'day', time: DateTime(2026, 12, 24, 23, 59), allDay: true),
      makeItem(
          id: 'early', type: ItemType.event, time: DateTime(2026, 12, 24, 14)),
      makeItem(id: 'other day', time: DateTime(2026, 12, 25, 9)),
    ], day: today, now: now);

    expect(ids(agenda.open), ['day', 'early', 'late']);
  });

  test('puts missed tasks apart, oldest first, and only on today', () {
    final items = [
      makeItem(id: 'b', time: DateTime(2026, 12, 23, 9)),
      makeItem(id: 'a', time: DateTime(2026, 12, 20, 9)),
      makeItem(id: 'this morning', time: DateTime(2026, 12, 24, 9)),
      makeItem(
          id: 'past event',
          type: ItemType.event,
          time: DateTime(2026, 12, 23, 9)),
    ];
    final agenda = Agenda.of(items, day: today, now: now);

    expect(ids(agenda.overdue), ['a', 'b']);
    expect(ids(agenda.open), ['this morning']);
    expect(agenda.open.single.isLate, isTrue);

    expect(Agenda.of(items, day: tomorrow, now: now).overdue, isEmpty);
    expect(ids(Agenda.of(items, day: yesterday, now: now).open),
        ['b', 'past event']);
  });

  test('shows a missed weekly task as overdue, and again on its next day', () {
    final item = makeItem(
      id: 'weekly',
      time: DateTime(2026, 12, 22, 9),
      repeat: Recurrence.weekly([DateTime.tuesday]).toRule(),
    );
    final agenda = Agenda.of([item], day: today, now: now);
    expect(agenda.overdue.single.time, DateTime(2026, 12, 22, 9));

    final next = Agenda.of([item], day: DateTime(2026, 12, 29), now: now);
    expect(ids(next.open), ['weekly']);
  });

  test('lists what was done that day', () {
    final agenda = Agenda.of(
        [
          makeItem(
              id: 'once', time: DateTime(2026, 12, 24, 9), status: 'completed'),
          // Completed today, so its next occurrence is tomorrow.
          makeItem(
              id: 'daily',
              time: DateTime(2026, 12, 25, 9),
              repeat: Recurrence.daily.toRule()),
        ],
        day: today,
        now: now,
        completed: {'daily'});

    expect(agenda.open, isEmpty);
    expect(ids(agenda.done), unorderedEquals(['once', 'daily']));
  });

  test('lists tasks without a date on today, important ones first', () {
    final items = [
      makeItem(id: 'some day'),
      makeItem(id: 'important', priority: 'high'),
      makeItem(id: 'note', type: ItemType.note),
      makeItem(id: 'step', parentId: 'some day'),
      makeItem(id: 'finished', status: 'completed'),
    ];
    final agenda = Agenda.of(items, day: today, now: now);
    expect(ids(agenda.undated), ['important', 'some day']);
    expect(Agenda.of(items, day: tomorrow, now: now).undated, isEmpty);
  });

  test('leaves alarms to their own page', () {
    final agenda = Agenda.of([
      makeItem(type: ItemType.alarm, time: DateTime(2026, 12, 24, 18)),
    ], day: today, now: now);
    expect(agenda.isEmpty, isTrue);
  });

  test('counts what is still to come, done and late', () {
    final agenda = Agenda.of([
      makeItem(id: 'a', time: DateTime(2026, 12, 24, 18)),
      makeItem(id: 'b', time: DateTime(2026, 12, 24, 9), status: 'completed'),
      makeItem(id: 'c'),
      makeItem(id: 'late', time: DateTime(2026, 12, 24, 8)),
      makeItem(id: 'old', time: DateTime(2026, 12, 20, 8)),
      makeItem(
          id: 'over',
          type: ItemType.event,
          time: DateTime(2026, 12, 24, 8),
          end: DateTime(2026, 12, 24, 9)),
    ], day: today, now: now);
    expect(agenda.pendingCount, 2);
    expect(ids(agenda.done), ['b']);
    expect(ids(agenda.late.toList()), ['old', 'late']);
  });

  test('puts what is late before what is important, the next first', () {
    final items = [
      makeItem(id: 'some day', priority: 'high'),
      makeItem(id: 'later', priority: 'high', time: DateTime(2026, 12, 30)),
      makeItem(id: 'soon', priority: 'high', time: DateTime(2026, 12, 25)),
      makeItem(id: 'late', time: DateTime(2026, 12, 20, 8)),
      makeItem(id: 'normal', time: DateTime(2026, 12, 24, 20)),
      makeItem(
          id: 'late and important',
          priority: 'high',
          time: DateTime(2026, 12, 21, 8)),
      makeItem(id: 'finished', priority: 'high', status: 'completed'),
      makeItem(id: 'step', priority: 'high', parentId: 'normal'),
      makeItem(
          id: 'over',
          type: ItemType.event,
          priority: 'high',
          time: DateTime(2026, 12, 23, 8)),
    ];
    final urgent = urgentOf(items,
        today: Agenda.of(items, day: today, now: now), now: now);
    expect(ids(urgent),
        ['late', 'late and important', 'soon', 'later', 'some day']);
  });
}
