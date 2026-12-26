import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:drift/drift.dart' show Value;
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppDatabase db;
  late ItemService service;
  late List<Set<String>> synced;

  /// Thursday, noon.
  var now = DateTime(2026, 12, 24, 12);

  setUp(() {
    now = DateTime(2026, 12, 24, 12);
    db = AppDatabase.forTesting(NativeDatabase.memory());
    synced = [];
    service = ItemService(
      db,
      onChanged: (closed) async => synced.add(closed),
      now: () => now,
    );
  });
  tearDown(() => db.close());

  Future<Item> read(String id) async => (await db.itemDao.getById(id))!;
  Future<List<int>> reminders(String id) =>
      db.itemDao.reminderMinutes(id).get();

  final due = DateTime(2026, 12, 26, 17, 30);

  test('a clock time means today if it is still ahead, else tomorrow', () {
    final yesterdayEvening = DateTime(2026, 12, 23, 23);
    expect(nextTimeLike(yesterdayEvening, now), DateTime(2026, 12, 24, 23));
    final noon = DateTime(2026, 12, 23, 12);
    expect(nextTimeLike(noon, now), DateTime(2026, 12, 25, 12));
  });

  group('undo', () {
    test('keeps what was changed since', () async {
      final item = await service
          .create(ItemDraft(type: ItemType.task, title: 'Buy milk', time: due));
      final undo = await service.reschedule(item.id, DateTime(2026, 12, 30, 9));
      await service.editText(item.id, title: 'Buy oat milk', notes: 'Two');
      await undo();

      final back = await read(item.id);
      expect(back.storedTime, due);
      expect(back.title, 'Buy oat milk');
      expect(back.notes, 'Two');
    });

    test('never mixes the old plan with a new one', () async {
      // Day, time, end, repetition and type only make sense together.
      Future<Item> undoAfter(
        ItemDraft draft, {
        required ItemDraft Function(ItemDraft) first,
        required ItemDraft Function(ItemDraft) then,
      }) async {
        final id = (await service.create(draft)).id;
        Future<ItemDraft> current() async => ItemDraft.of(await read(id),
            reminders: (await reminders(id)).toSet());
        final undo = await service.edit(id, first(await current()));
        final wanted = then(await current());
        await service.edit(id, wanted);
        await undo();
        final back = ItemDraft.of(await read(id), reminders: const {});
        expect(back.hasPlanOf(wanted), isTrue, reason: draft.title);
        return read(id);
      }

      final exam = ItemDraft(
          type: ItemType.event,
          title: 'Exam',
          time: DateTime(2026, 12, 26, 0),
          end: DateTime(2026, 12, 26, 0, 30));
      await undoAfter(exam,
          first: (d) => d.movedTo(endOfDay(d.time!), allDay: true),
          then: (d) => d.at(hour: 15, minute: 0, now: now));
      await undoAfter(exam,
          first: (d) => d.copyWith(clearTime: true),
          then: (d) => d.movedTo(endOfDay(DateTime(2027, 1, 5)), allDay: true));
      await undoAfter(
          ItemDraft(
              type: ItemType.task,
              title: 'Gym on Mondays',
              time: DateTime(2026, 12, 28, 18),
              recurrence: Recurrence.weekly(const [1])),
          first: (d) => d.copyWith(clearRecurrence: true),
          then: (d) => d.movedTo(DateTime(2026, 12, 30, 18), allDay: false));
      final lab = await undoAfter(
          ItemDraft(type: ItemType.task, title: 'Lab', time: due),
          first: (d) => d.copyWith(type: ItemType.event),
          then: (d) => d.movedTo(DateTime(2026, 12, 27, 18), allDay: false));
      expect(lab.deadline, isNull, reason: 'only one time is kept');
    });

    test('keeps reminders that were chosen since', () async {
      final item = await service
          .create(const ItemDraft(type: ItemType.task, title: 'Buy milk'));
      final undo = await service.moveToDay(item.id, DateTime(2026, 12, 28));
      await service.edit(
          item.id,
          ItemDraft(
              type: ItemType.task,
              title: 'Buy milk',
              time: due,
              reminders: const {15}));
      await undo();

      expect(await reminders(item.id), [15]);
      expect((await read(item.id)).storedTime, due);
    });
  });

  group('creating', () {
    test('a repeating item starts with the next time that is still ahead',
        () async {
      ItemDraft daily(DateTime time, {DateTime? end, bool allDay = false}) =>
          ItemDraft(
            type: ItemType.event,
            title: 'Class',
            time: time,
            end: end,
            allDay: allDay,
            recurrence: Recurrence.daily,
          );
      final late = await service.create(
          daily(DateTime(2026, 12, 24, 9), end: DateTime(2026, 12, 24, 10)));
      expect(late.storedTime, DateTime(2026, 12, 25, 9));
      expect(late.storedEnd, DateTime(2026, 12, 25, 10));

      final ahead = await service.create(daily(DateTime(2026, 12, 24, 15)));
      expect(ahead.storedTime, DateTime(2026, 12, 24, 15));

      final today = await service
          .create(daily(DateTime(2026, 12, 24, 23, 59), allDay: true));
      expect(today.storedTime, DateTime(2026, 12, 24, 23, 59));
      expect(today.isAllDay, isTrue);
    });

    test('saves every field and tells the phone', () async {
      final item = await service.create(ItemDraft(
        type: ItemType.event,
        title: '  Exam ',
        notes: 'Bring a pen',
        time: due,
        end: due.add(const Duration(hours: 2)),
        place: 'Room 4',
        priority: ItemPriority.high,
        reminders: const {0, 60},
      ));

      final saved = await read(item.id);
      expect(saved.title, 'Exam');
      expect(saved.type, ItemType.event);
      expect(saved.storedTime, due);
      expect(saved.storedEnd, DateTime(2026, 12, 26, 19, 30));
      expect(saved.location, 'Room 4');
      expect(saved.priority, 'high');
      expect(await reminders(item.id), [0, 60]);
      expect(synced, hasLength(1));
    });

    test('an item with a time reminds, unless the user said otherwise',
        () async {
      final spoken = await service
          .create(ItemDraft(type: ItemType.task, title: 'a', time: due));
      final silent = await service.create(ItemDraft(
          type: ItemType.task, title: 'b', time: due, reminders: const {}));
      final undated = await service
          .create(const ItemDraft(type: ItemType.task, title: 'c'));

      expect(await reminders(spoken.id), [0]);
      expect(await reminders(silent.id), isEmpty);
      expect(await reminders(undated.id), isEmpty);
    });

    test('a one-time alarm in the past moves to the next day', () async {
      final alarm = await service.create(ItemDraft(
          type: ItemType.alarm, title: 'Up', time: DateTime(2026, 12, 24, 7)));

      expect(alarm.storedTime, DateTime(2026, 12, 25, 7));
    });

    test('a repeating item starts on a day that its rule allows', () async {
      final item = await service.create(ItemDraft(
        type: ItemType.task,
        title: 'Gym',
        time: DateTime(2026, 12, 24, 18),
        recurrence: Recurrence.weekly([1, 3]),
      ));

      expect(item.storedTime, DateTime(2026, 12, 28, 18));
    });

    test('can be undone completely', () async {
      final item = await service
          .create(const ItemDraft(type: ItemType.task, title: 'a'));
      await service.undoCreate(item.id);

      expect(await db.itemDao.getById(item.id), isNull);
    });
  });

  group('completing', () {
    test('finishes a task with its open subtasks, and undo opens both',
        () async {
      final task = await service
          .create(ItemDraft(type: ItemType.task, title: 'a', time: due));
      final step = await service.create(
          ItemDraft(type: ItemType.task, title: 'b', parentId: task.id));

      final undo = await service.complete(task.id);
      expect((await read(task.id)).isDone, isTrue);
      expect((await read(step.id)).isDone, isTrue);
      expect(synced.last, {task.id, step.id});

      await undo();
      expect((await read(task.id)).isOpen, isTrue);
      expect((await read(step.id)).isOpen, isTrue);
      expect(await reminders(task.id), [0], reason: 'nothing was lost');
    });

    test('a repeating task moves on and remembers the day', () async {
      final daily = await service.create(ItemDraft(
        type: ItemType.task,
        title: 'Read',
        time: DateTime(2026, 12, 24, 20),
        recurrence: Recurrence.daily,
      ));

      final undo = await service.complete(daily.id);

      final after = await read(daily.id);
      expect(after.isOpen, isTrue);
      expect(after.storedTime, DateTime(2026, 12, 25, 20));
      expect(await db.itemDao.watchCompletedOn(20261224).first, {daily.id});

      await undo();
      expect((await read(daily.id)).storedTime, DateTime(2026, 12, 24, 20));
      expect(await db.itemDao.watchCompletedOn(20261224).first, isEmpty);
    });

    test('a repeating task that was missed for days completes the latest',
        () async {
      final daily = await service.create(ItemDraft(
        type: ItemType.task,
        title: 'Read',
        time: DateTime(2026, 12, 24, 20),
        recurrence: Recurrence.daily,
      ));
      now = DateTime(2026, 12, 28, 21);

      await service.complete(daily.id);

      expect((await read(daily.id)).storedTime, DateTime(2026, 12, 29, 20));
    });

    test('pressing Done on an old notification does not skip a day', () async {
      final daily = await service.create(ItemDraft(
        type: ItemType.task,
        title: 'Read',
        time: DateTime(2026, 12, 24, 20),
        recurrence: Recurrence.daily,
      ));
      final occurrence = daily.storedTime!;

      await service.complete(daily.id, occurrence: occurrence);
      await service.complete(daily.id, occurrence: occurrence);

      expect((await read(daily.id)).storedTime, DateTime(2026, 12, 25, 20));
    });

    test('skipping a repeating task does not count as done', () async {
      now = DateTime(2026, 12, 24, 7);
      final weekly = await service.create(ItemDraft(
        type: ItemType.task,
        title: 'Bins',
        time: DateTime(2026, 12, 24, 8),
        recurrence: Recurrence.weekly([4]),
      ));

      await service.skip(weekly.id);

      expect((await read(weekly.id)).storedTime, DateTime(2026, 12, 31, 8));
      expect(await db.itemDao.watchCompletedOn(20261224).first, isEmpty);
    });

    test('a repeating event keeps its length', () async {
      final event = await service.create(ItemDraft(
        type: ItemType.event,
        title: 'Class',
        time: DateTime(2026, 12, 24, 14),
        end: DateTime(2026, 12, 24, 15, 30),
        recurrence: Recurrence.weekly([4]),
      ));

      await service.complete(event.id);

      final after = await read(event.id);
      expect(after.storedTime, DateTime(2026, 12, 31, 14));
      expect(after.storedEnd, DateTime(2026, 12, 31, 15, 30));
    });

    test('today can be opened again for a repeating task', () async {
      final daily = await service.create(ItemDraft(
        type: ItemType.task,
        title: 'Read',
        time: DateTime(2026, 12, 24, 20),
        recurrence: Recurrence.daily,
      ));
      await service.complete(daily.id);

      await service.reopen(daily.id, day: now);

      expect((await read(daily.id)).storedTime, DateTime(2026, 12, 24, 20));
      expect(await db.itemDao.watchCompletedOn(20261224).first, isEmpty);
    });
  });

  group('deleting', () {
    test('hides the item and its subtasks, and undo brings both back',
        () async {
      final task = await service
          .create(ItemDraft(type: ItemType.task, title: 'a', time: due));
      final step = await service.create(
          ItemDraft(type: ItemType.task, title: 'b', parentId: task.id));

      final undo = await service.delete(task.id);
      expect(await db.itemDao.getAllActive(), isEmpty);
      expect(synced.last, {task.id, step.id});

      await undo();
      expect(await db.itemDao.getAllActive(), hasLength(2));
      expect(await reminders(task.id), [0]);
    });

    test('removes for good what was deleted more than 30 days ago', () async {
      final old = await service
          .create(const ItemDraft(type: ItemType.note, title: 'old'));
      await service.delete(old.id);
      now = now.add(const Duration(days: 20));
      final recent = await service
          .create(const ItemDraft(type: ItemType.note, title: 'new'));
      await service.delete(recent.id);
      now = now.add(const Duration(days: 11));

      await service.purgeDeleted();

      expect(await db.itemDao.getById(old.id), isNull);
      expect(await db.itemDao.getById(recent.id), isNotNull);
    });
  });

  group('changing', () {
    test('a new time moves the reminders with it', () async {
      final task = await service.create(ItemDraft(
          type: ItemType.task, title: 'a', time: due, reminders: const {30}));

      final undo = await service.reschedule(task.id, DateTime(2026, 12, 30, 9));
      expect((await read(task.id)).storedTime, DateTime(2026, 12, 30, 9));
      expect(await reminders(task.id), [30]);

      await undo();
      expect((await read(task.id)).storedTime, due);
    });

    test('moving to a day keeps the time of day', () async {
      final task = await service
          .create(ItemDraft(type: ItemType.task, title: 'a', time: due));

      await service.moveToDay(task.id, DateTime(2027, 1, 2));

      expect((await read(task.id)).storedTime, DateTime(2027, 1, 2, 17, 30));
    });

    test('an edit saves the whole form', () async {
      final task = await service
          .create(ItemDraft(type: ItemType.task, title: 'a', time: due));
      final draft = ItemDraft.of(await read(task.id), reminders: {0});

      await service.edit(
        task.id,
        draft.copyWith(title: 'b', clearTime: true, priority: ItemPriority.low),
      );

      final saved = await read(task.id);
      expect(saved.title, 'b');
      expect(saved.priority, 'low');
      expect(saved.storedTime, isNull);
      expect(await reminders(task.id), isEmpty);
    });

    test('a new time ends a snooze', () async {
      final task = await service
          .create(ItemDraft(type: ItemType.task, title: 'a', time: due));
      await service.snooze(task.id, now.add(const Duration(hours: 1)));
      expect((await read(task.id)).snoozedUntil, isNotNull);

      await service.reschedule(task.id, DateTime(2026, 12, 30, 9));

      expect((await read(task.id)).snoozedUntil, isNull);
    });

    test('an alarm switched on again rings at the next possible time',
        () async {
      final alarm = await service.create(ItemDraft(
          type: ItemType.alarm, title: 'Up', time: DateTime(2026, 12, 25, 7)));
      await service.setAlarmOn(alarm.id, on: false);
      expect((await read(alarm.id)).nextRing(now), isNull);
      now = DateTime(2026, 12, 27, 12);

      await service.setAlarmOn(alarm.id, on: true);

      final on = await read(alarm.id);
      expect(on.nextRing(now), DateTime(2026, 12, 28, 7));
    });

    test('an alarm that has rung stays silent when it is only renamed',
        () async {
      final alarm = await service.create(ItemDraft(
          type: ItemType.alarm, title: 'Up', time: DateTime(2026, 12, 25, 7)));
      now = DateTime(2026, 12, 25, 8);

      await service.edit(
          alarm.id,
          ItemDraft.of(await read(alarm.id), reminders: {})
              .copyWith(title: 'Bus'));
      expect((await read(alarm.id)).title, 'Bus');
      expect((await read(alarm.id)).nextRing(now), isNull);

      await service.edit(
          alarm.id,
          ItemDraft.of(await read(alarm.id), reminders: {})
              .copyWith(time: DateTime(2026, 12, 25, 9)));
      expect((await read(alarm.id)).nextRing(now), DateTime(2026, 12, 25, 9));
    });

    test('a repeating alarm that is made to ring once rings again', () async {
      final alarm = await service.create(ItemDraft(
          type: ItemType.alarm,
          title: 'Up',
          time: DateTime(2026, 12, 25, 7),
          recurrence: Recurrence.daily));
      now = DateTime(2026, 12, 28, 8);

      await service.edit(
          alarm.id,
          ItemDraft.of(await read(alarm.id), reminders: {})
              .copyWith(clearRecurrence: true));

      expect((await read(alarm.id)).nextRing(now), DateTime(2026, 12, 29, 7));
    });

    test('a copy has everything, including reminders and subtasks', () async {
      final task = await service.create(ItemDraft(
        type: ItemType.task,
        title: 'a',
        time: due,
        notes: 'n',
        recurrence: Recurrence.weekly([6]),
        reminders: const {15},
      ));
      await service.create(
          ItemDraft(type: ItemType.task, title: 'step', parentId: task.id));

      final copy = await service.duplicate(task.id);

      expect(copy.id, isNot(task.id));
      expect(copy.title, 'a (copy)');
      expect(copy.notes, 'n');
      expect(copy.storedTime, due);
      expect(copy.recurrence, Recurrence.weekly([6]));
      expect(await reminders(copy.id), [15]);
      final steps = await db.itemDao.subtasks(copy.id).get();
      expect(steps.single.title, 'step');
    });
  });

  test('a failure in the middle of a change leaves nothing half done',
      () async {
    final broken = ItemService(db, onChanged: (_) async {}, now: () => now);
    await expectLater(
      broken.create(ItemDraft(
          type: ItemType.task, title: 'a', workspaceId: 'missing', time: due)),
      throwsA(anything),
    );

    expect(await db.itemDao.getAllActive(), isEmpty);
    expect(await db.itemDao.getAllReminders(), isEmpty);
  });

  test('a phone that refuses alerts does not stop the saving', () async {
    final service = ItemService(
      db,
      onChanged: (_) async => throw StateError('refused'),
      now: () => now,
    );

    await service.create(const ItemDraft(type: ItemType.task, title: 'a'));

    expect(await db.itemDao.getAllActive(), hasLength(1));
  });

  group('moving overdue items to today', () {
    Future<Item> add(DateTime time, {bool allDay = false, Recurrence? rule}) =>
        service.create(ItemDraft(
            type: ItemType.task,
            title: 'Report',
            time: time,
            allDay: allDay,
            recurrence: rule));

    test('keeps a time that is still ahead', () async {
      final item = await add(DateTime(2026, 12, 23, 17));
      await service.moveToToday([item.id]);
      expect((await read(item.id)).storedTime, DateTime(2026, 12, 24, 17));
    });

    test('drops a time that has passed, or it would be late again', () async {
      final item = await add(DateTime(2026, 12, 23, 9));
      final undo = await service.moveToToday([item.id]);

      final moved = await read(item.id);
      expect(moved.isAllDay, isTrue);
      expect(moved.isOverdueAt(now), isFalse);
      expect(dayOf(moved.storedTime!), DateTime(2026, 12, 24));

      await undo();
      final back = await read(item.id);
      expect(back.storedTime, DateTime(2026, 12, 23, 9));
      expect(back.isAllDay, isFalse);
      expect(await reminders(item.id), [0]);
    });
  });

  group('found in review:', () {
    Future<ItemDraft> open(String id) async =>
        ItemDraft.of(await read(id), reminders: (await reminders(id)).toSet());

    test('a date added later brings the usual reminder', () async {
      service = ItemService(db,
          onChanged: (_) async {}, standardReminder: () => 10, now: () => now);
      final task = await service
          .create(const ItemDraft(type: ItemType.task, title: 'Call mum'));
      await service.edit(task.id, (await open(task.id)).copyWith(time: due));
      expect(await reminders(task.id), [10]);

      final note = await service
          .create(const ItemDraft(type: ItemType.note, title: 'Tickets'));
      await service.edit(note.id,
          (await open(note.id)).copyWith(type: ItemType.task, time: due));
      expect(await reminders(note.id), [10]);
    });

    test('"never remind" stays, whatever else changes', () async {
      final task = await service.create(ItemDraft(
          type: ItemType.task, title: 'a', time: due, reminders: const {}));
      await service.edit(
          task.id,
          (await open(task.id))
              .copyWith(title: 'b', time: DateTime(2026, 12, 27, 9)));
      expect(await reminders(task.id), isEmpty);
    });

    test('an empty title keeps the old one', () async {
      final task = await service
          .create(const ItemDraft(type: ItemType.task, title: 'Call mum'));
      await service.edit(
          task.id, (await open(task.id)).copyWith(title: ' ', notes: 'n'));
      expect((await read(task.id)).title, 'Call mum');
      expect((await read(task.id)).notes, 'n');
    });

    test('steps follow their task to another workspace', () async {
      final spaces = WorkspaceService(db, service);
      final a = await spaces.create('A');
      final b = await spaces.create('B');
      final task = await service.create(
          ItemDraft(type: ItemType.task, title: 'Pack', workspaceId: a.id));
      final step = await service.create(ItemDraft(
          type: ItemType.task,
          title: 'Socks',
          parentId: task.id,
          workspaceId: a.id));
      await service.edit(
          task.id, (await open(task.id)).copyWith(workspaceId: b.id));
      await spaces.delete(a.id, withItems: true);
      expect((await read(step.id)).deletedAt, isNull);
    });

    test('a copy keeps the files', () async {
      final task = await service
          .create(const ItemDraft(type: ItemType.task, title: 'Bill'));
      await db.into(db.attachments).insert(AttachmentsCompanion.insert(
          id: 'f',
          itemId: task.id,
          fileName: 'f.jpg',
          displayName: 'bill.jpg',
          mimeType: 'image/jpeg',
          createdAt: 1));
      final copy = await service.duplicate(task.id);
      final file = (await db.itemDao.attachmentsOf(copy.id).get()).single;
      expect((file.fileName, file.displayName), ('f.jpg', 'bill.jpg'));
    });

    test('opening a day that the new rule leaves out keeps the rule', () async {
      now = DateTime(2026, 12, 23, 12); // Wednesday
      final gym = await service.create(ItemDraft(
          type: ItemType.task,
          title: 'Gym',
          time: DateTime(2026, 12, 23, 18),
          recurrence: Recurrence.weekly([1, 3])));
      await service.complete(gym.id);
      await service.edit(
          gym.id,
          ItemDraft.of(await read(gym.id), reminders: const {0}).copyWith(
              time: DateTime(2026, 12, 25, 18),
              recurrence: Recurrence.weekly([5])));

      await service.reopen(gym.id, day: DateTime(2026, 12, 23));

      final after = await read(gym.id);
      expect(after.recurrence, Recurrence.weekly([5]));
      expect(after.storedTime, DateTime(2026, 12, 25, 18));
      expect(await db.itemDao.watchCompletedOn(20261223).first, isEmpty);
    });

    test('a finished task that is made to repeat is open again', () async {
      final task = await service.create(ItemDraft(
          type: ItemType.task,
          title: 'Read',
          time: DateTime(2026, 12, 24, 13)));
      await service.complete(task.id);
      now = DateTime(2026, 12, 24, 14);
      await service.edit(
          task.id,
          ItemDraft.of(await read(task.id), reminders: const {0})
              .copyWith(recurrence: Recurrence.daily));

      final after = await read(task.id);
      expect(after.isOpen, isTrue);
      expect(after.storedTime, DateTime(2026, 12, 25, 13),
          reason: 'today was done');
    });

    test('a repeating task that was closed as a whole can be opened', () async {
      final task = await service.create(ItemDraft(
          type: ItemType.task,
          title: 'Read',
          time: DateTime(2026, 12, 24, 13),
          recurrence: Recurrence.daily));
      await (db.update(db.items)..where((t) => t.id.equals(task.id)))
          .write(const ItemsCompanion(status: Value('completed')));

      await service.reopen(task.id, day: now);

      expect((await read(task.id)).isOpen, isTrue);
    });

    test('skipping a repeating event skips the one that comes next', () async {
      now = DateTime(2026, 12, 21, 8); // Monday
      final sync = await service.create(ItemDraft(
          type: ItemType.event,
          title: 'Sync',
          time: DateTime(2026, 12, 21, 10),
          recurrence: Recurrence.weekly([1])));
      now = DateTime(2026, 12, 24, 12);
      expect((await read(sync.id)).timeAt(now), DateTime(2026, 12, 28, 10),
          reason: 'an event that has passed is over');

      await service.skip(sync.id);

      expect((await read(sync.id)).storedTime, DateTime(2027, 1, 4, 10));
    });

    test('completing a repeating event completes the one that is over',
        () async {
      now = DateTime(2026, 12, 21, 8); // Monday
      final sync = await service.create(ItemDraft(
          type: ItemType.event,
          title: 'Sync',
          time: DateTime(2026, 12, 14, 10),
          recurrence: Recurrence.weekly([1])));
      now = DateTime(2026, 12, 24, 12);

      await service.complete(sync.id);

      expect((await read(sync.id)).storedTime, DateTime(2026, 12, 28, 10));
      expect(await db.itemDao.watchCompletedOn(20261221).first, {sync.id});

      now = DateTime(2026, 12, 28, 9);
      await service.complete(sync.id);
      expect((await read(sync.id)).storedTime, DateTime(2027, 1, 4, 10),
          reason: 'the one of today may be done before its time');
    });

    test('what is done and gets a time ahead is open again', () async {
      for (final type in [ItemType.task, ItemType.event]) {
        final item = await service.create(ItemDraft(
            type: type, title: 'Exam', time: DateTime(2026, 12, 24, 9)));
        await service.complete(item.id);

        final draft = ItemDraft.of(await read(item.id), reminders: const {0});
        await service.edit(item.id, draft.copyWith(title: 'Maths exam'));
        expect((await read(item.id)).isDone, isTrue);

        await service.edit(
            item.id, draft.copyWith(time: DateTime(2026, 12, 23, 9)));
        expect((await read(item.id)).isDone, isTrue,
            reason: 'a correction of the past');

        await service.edit(
            item.id, draft.copyWith(time: DateTime(2026, 12, 28, 10)));
        expect((await read(item.id)).isOpen, isTrue);
      }
    });

    test('an alarm that is off becomes something that is open', () async {
      final alarm = await service
          .create(ItemDraft(type: ItemType.alarm, title: 'Dentist', time: due));
      await service.setAlarmOn(alarm.id, on: false);
      final draft = ItemDraft.of(await read(alarm.id), reminders: const {0});
      await service.edit(alarm.id, draft.copyWith(type: ItemType.event));
      expect((await read(alarm.id)).isOpen, isTrue);
    });

    test('a repeating alarm of long ago becomes a task of today', () async {
      now = DateTime(2026, 12, 1, 12);
      final alarm = await service.create(ItemDraft(
          type: ItemType.alarm,
          title: 'Water',
          time: DateTime(2026, 12, 2, 18),
          recurrence: Recurrence.daily));
      now = DateTime(2026, 12, 24, 12);
      final draft = ItemDraft.of(await read(alarm.id), reminders: const {0});
      await service.edit(alarm.id, draft.copyWith(type: ItemType.task));
      expect((await read(alarm.id)).storedTime, DateTime(2026, 12, 24, 18));
    });

    test('opening an older day does not bring back days that are done',
        () async {
      now = DateTime(2026, 12, 22, 8);
      final daily = await service.create(ItemDraft(
          type: ItemType.task,
          title: 'Read',
          time: DateTime(2026, 12, 22, 9),
          recurrence: Recurrence.daily));
      now = DateTime(2026, 12, 24, 12);
      for (var day = 22; day <= 24; day++) {
        await service.complete(daily.id,
            occurrence: DateTime(2026, 12, day, 9));
      }
      await service.reopen(daily.id, day: DateTime(2026, 12, 22));
      expect((await read(daily.id)).storedTime, DateTime(2026, 12, 25, 9));
      expect(await db.itemDao.watchCompletedOn(20261222).first, isEmpty);
      expect(await db.itemDao.watchCompletedOn(20261224).first, {daily.id});

      await service.reopen(daily.id, day: DateTime(2026, 12, 24));
      expect((await read(daily.id)).storedTime, DateTime(2026, 12, 24, 9));
    });
  });
}
