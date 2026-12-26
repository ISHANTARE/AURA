import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:aura/features/reminders/data/alerts_channel.dart';
import 'package:aura/features/reminders/domain/alert_sync.dart';
import 'package:drift/native.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../helpers/fake_alerts.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late FakeAlerts phone;
  late AlertSync sync;
  late ItemService items;

  var now = DateTime(2026, 12, 24, 12);
  final due = DateTime(2026, 12, 24, 18);

  setUp(() {
    now = DateTime(2026, 12, 24, 12);
    SharedPreferences.setMockInitialValues(
        {'BRIEFING_ENABLED': false, 'NUDGES_ENABLED': false});
    db = AppDatabase.forTesting(NativeDatabase.memory());
    phone = FakeAlerts()..install();
    sync = AlertSync(db, now: () => now);
    items = ItemService(db, onChanged: sync.run, now: () => now);
  });
  tearDown(() => db.close());

  test('the phone always holds exactly what the items ask for', () async {
    final task = await items
        .create(ItemDraft(type: ItemType.task, title: 'Call', time: due));
    expect(phone.alerts.single['at'], due.millisecondsSinceEpoch);

    await items.reschedule(task.id, DateTime(2026, 12, 25, 9));
    expect(phone.alerts.single['at'],
        DateTime(2026, 12, 25, 9).millisecondsSinceEpoch);
    expect(phone.closed, {task.id});

    await items.complete(task.id);
    expect(phone.alerts, isEmpty);
  });

  test('Done on a notification completes the item once', () async {
    final daily = await items.create(ItemDraft(
      type: ItemType.task,
      title: 'Read',
      time: due,
      recurrence: Recurrence.daily,
    ));
    phone.actions = [
      {
        'id': '1',
        'type': 'done',
        'itemId': daily.id,
        'dueAt': due.millisecondsSinceEpoch
      },
    ];

    await sync.applyActions(items);
    await sync.applyActions(items);

    final after = await db.itemDao.getById(daily.id);
    expect(after!.storedTime, DateTime(2026, 12, 25, 18));
    expect(phone.actions, isEmpty);
  });

  test('Snooze on a notification is saved with the item', () async {
    final task = await items
        .create(ItemDraft(type: ItemType.task, title: 'Call', time: due));
    final until = DateTime(2026, 12, 24, 18, 10);
    phone.actions = [
      {
        'id': '1',
        'type': 'snooze',
        'itemId': task.id,
        'until': until.millisecondsSinceEpoch
      },
    ];

    await sync.applyActions(items);

    final after = await db.itemDao.getById(task.id);
    expect(after!.snoozedUntil, until.millisecondsSinceEpoch);
    expect(phone.alerts.map((a) => a['at']),
        contains(until.millisecondsSinceEpoch));
  });

  test('a button for an item that is gone does not block the others', () async {
    final task = await items
        .create(ItemDraft(type: ItemType.task, title: 'Call', time: due));
    phone.actions = [
      {'id': '1', 'type': 'done', 'itemId': 'gone'},
      {'id': '2', 'type': 'done', 'itemId': task.id},
    ];

    await sync.applyActions(items);

    expect((await db.itemDao.getById(task.id))!.isDone, isTrue);
    expect(phone.actions, isEmpty);
  });

  test('a button is kept if its change could not be saved', () async {
    final task = await items
        .create(ItemDraft(type: ItemType.task, title: 'Call', time: due));
    phone.actions = [
      {'id': '1', 'type': 'done', 'itemId': task.id},
    ];
    await sync.applyActions(_BrokenItems(db));
    expect(phone.actions, hasLength(1));

    await sync.applyActions(items);
    expect((await db.itemDao.getById(task.id))!.isDone, isTrue);
    expect(phone.actions, isEmpty);
  });

  test('Done after Snooze completes the day the reminder was about', () async {
    final sunday = DateTime(2026, 12, 27, 9);
    final monday = DateTime(2026, 12, 28, 9);
    final daily = await items.create(ItemDraft(
        type: ItemType.task,
        title: 'Read',
        time: sunday,
        recurrence: Recurrence.daily,
        reminders: const {1440}));
    phone.actions = [
      {
        'id': '1',
        'type': 'snooze',
        'itemId': daily.id,
        'dueAt': monday.millisecondsSinceEpoch,
        'until': DateTime(2026, 12, 27, 9, 10).millisecondsSinceEpoch,
      },
    ];
    await sync.applyActions(items);

    final snoozed =
        phone.alerts.singleWhere((a) => '${a['id']}'.endsWith('/snooze'));
    expect(snoozed['dueAt'], monday.millisecondsSinceEpoch);
  });

  test('switches in Settings decide about the briefing', () async {
    await items
        .create(ItemDraft(type: ItemType.task, title: 'Call', time: due));
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('BRIEFING_ENABLED', true);
    await prefs.setInt('BRIEFING_HOUR', 15);

    await sync.run();

    final briefing = phone.alerts.firstWhere((a) => a['kind'] == 'briefing');
    expect(briefing['at'], DateTime(2026, 12, 24, 15).millisecondsSinceEpoch);
  });

  test('in a new time zone, items keep their time on the clock', () async {
    final task = await items
        .create(ItemDraft(type: ItemType.task, title: 'Call', time: due));
    phone.zoneShift = const Duration(hours: 3);

    await sync.followTimeZone();

    final after = await db.itemDao.getById(task.id);
    expect(after!.storedTime, due.add(const Duration(hours: 3)));
    expect(phone.alerts.single['at'],
        due.add(const Duration(hours: 3)).millisecondsSinceEpoch);

    // The zone is only noted once the new times are saved.
    await sync.followTimeZone();
    expect((await db.itemDao.getById(task.id))!.storedTime,
        due.add(const Duration(hours: 3)));
  });

  test('what lay in the hours that a journey skips is not lost', () async {
    // The clock jumps from 12:00 to 17:30.
    Future<String> create(ItemType type, int hour, [int minute = 0]) async =>
        (await items.create(ItemDraft(
                type: type,
                title: '$hour',
                time: DateTime(2026, 12, 24, hour, minute),
                reminders: type == ItemType.event ? const {60} : null)))
            .id;
    now = DateTime(2026, 12, 24, 9);
    final rang = await create(ItemType.alarm, 11);
    final snoozed = await create(ItemType.task, 10);
    final pill = await create(ItemType.task, 15);
    final alarm = await create(ItemType.alarm, 16);
    final meeting = await create(ItemType.event, 18);
    final evening = await create(ItemType.task, 20);
    now = DateTime(2026, 12, 24, 12);
    await items.snooze(snoozed, DateTime(2026, 12, 24, 11, 30));
    phone.zoneShift = const Duration(hours: -5, minutes: -30);

    await sync.followTimeZone();

    final at = {
      for (final a in phone.alerts)
        a['itemId']: DateTime.fromMillisecondsSinceEpoch(a['at']! as int),
    };
    // Android delivers at once what is past, and says that it is late.
    expect(at[pill], DateTime(2026, 12, 24, 9, 30));
    expect(at[alarm], DateTime(2026, 12, 24, 10, 30));
    expect(at[meeting], DateTime(2026, 12, 24, 11, 30));
    expect(at[evening], DateTime(2026, 12, 24, 14, 30));
    // These have come before the journey.
    expect(at.keys, isNot(contains(rang)));
    expect(at.keys, isNot(contains(snoozed)));

    // Once it was handed over, it is not planned again.
    await sync.run();
    expect(phone.alerts.map((a) => a['itemId']), [evening]);
  });

  test('an alarm that has rung is not on again in an earlier zone', () async {
    now = DateTime(2026, 12, 24, 6);
    final alarm = await items.create(ItemDraft(
        type: ItemType.alarm, title: 'Up', time: DateTime(2026, 12, 24, 7)));
    now = DateTime(2026, 12, 24, 7, 30);
    phone.zoneShift = const Duration(hours: 1);

    await sync.catchUp(items);

    final after = (await db.itemDao.getById(alarm.id))!;
    expect(after.nextRing(now), isNull);
    expect(phone.alerts, isEmpty);
    // It still says 7 o'clock, which is 8 here.
    expect(after.storedTime!.hour, 8);
  });

  test('after a journey, buttons are saved before the times move', () async {
    final late = DateTime(2026, 12, 25, 23);
    final daily = await items.create(ItemDraft(
        type: ItemType.task,
        title: 'Read',
        time: late,
        recurrence: Recurrence.daily));
    phone.zoneShift = const Duration(hours: 3);
    phone.actions = [
      {
        'id': '1',
        'type': 'done',
        'itemId': daily.id,
        'dueAt': late.millisecondsSinceEpoch,
      },
    ];

    await sync.catchUp(items);

    expect(await db.itemDao.watchCompletedOn(20261225).first, {daily.id});
    expect((await db.itemDao.getById(daily.id))!.storedTime,
        DateTime(2026, 12, 27, 2));
  });

  test('a button that cannot be saved does not stop the rest', () async {
    final task = await items
        .create(ItemDraft(type: ItemType.task, title: 'Call', time: due));
    phone.alerts = [];
    phone.failsToTellActions = true;

    await sync.catchUp(items);

    expect(phone.alerts.single['itemId'], task.id);
  });

  test('two changes at the same moment end with the latest state', () async {
    final task = await items
        .create(ItemDraft(type: ItemType.task, title: 'Call', time: due));

    await Future.wait([
      items.reschedule(task.id, DateTime(2026, 12, 25, 9)),
      items.complete(task.id),
    ]);

    final item = await db.itemDao.getById(task.id);
    expect(phone.alerts.isEmpty, item!.isDone);
  });

  test('reads the state of the permissions', () async {
    phone.status['exactAlarms'] = false;

    final status = await const AlertsChannel().status();

    expect(status.notifications, isTrue);
    expect(status.isReady, isFalse);
  });
}

class _BrokenItems extends ItemService {
  _BrokenItems(super.db) : super(onChanged: (_) async {});

  @override
  Future<Undo> complete(String id, {DateTime? occurrence}) =>
      throw StateError('The database is busy.');
}
