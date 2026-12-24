import 'package:drift/drift.dart' hide isNotNull, isNull;
import 'package:drift/native.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;
import 'package:aura/database/app_database.dart';
import 'package:aura/features/reminders/data/services/notification_service.dart';
import 'package:aura/features/reminders/domain/services/notification_actions.dart';
import 'package:aura/features/reminders/domain/services/notification_ids.dart';
import 'package:aura/features/reminders/domain/services/reminder_scheduling_service.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late AppDatabase db;
  late NotificationActions actions;
  final pluginCalls = <MethodCall>[];

  /// What is on disk, as opposed to what one isolate has cached.
  final storedPrefs = <String, Object>{};

  setUpAll(() {
    driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
    tz.initializeTimeZones();
    tz.setLocalLocation(tz.getLocation('UTC'));
    final messenger =
        TestWidgetsFlutterBinding.instance.defaultBinaryMessenger;

    messenger.setMockMethodCallHandler(
        const MethodChannel('dexterous.com/flutter/local_notifications'),
        (call) async {
      pluginCalls.add(call);
      return null;
    });
    messenger.setMockMethodCallHandler(
        const MethodChannel('plugins.flutter.io/shared_preferences'),
        (call) async {
      if (call.method.startsWith('getAll')) {
        return Map<String, Object>.of(storedPrefs);
      }
      if (call.method.startsWith('clear')) {
        storedPrefs.clear();
        return true;
      }
      final args = call.arguments as Map;
      if (call.method == 'remove') {
        storedPrefs.remove(args['key']);
      } else {
        storedPrefs[args['key'] as String] = args['value'] as Object;
      }
      return true;
    });
  });

  setUp(() async {
    storedPrefs.clear();
    await (await SharedPreferences.getInstance()).reload();
    db = AppDatabase.forTesting(NativeDatabase.memory());
    final notifications = NotificationService()
      ..canScheduleExactAlarmsProbe = () async => true;
    actions = NotificationActions(
      db: db,
      scheduling:
          ReminderSchedulingService(db: db, notifications: notifications),
    );

    final now = DateTime.now().millisecondsSinceEpoch;
    await ItemDao(db).insertItem(ItemsCompanion.insert(
      id: 'item-1',
      title: 'Call the bank',
      category: 'reminder',
      kind: 'task',
      deadline: Value(now),
      createdAt: now,
      updatedAt: now,
    ));
    await db.into(db.remindersSchedule).insert(
        RemindersScheduleCompanion.insert(
            id: 'row-1',
            itemId: 'item-1',
            offsetValue: 0,
            offsetUnit: 'minutes',
            fireAt: now));
    pluginCalls.clear();
  });

  tearDown(() => db.close());

  Future<Item> item() async => (await ItemDao(db).getById('item-1'))!;

  test('MARK DONE completes the item and cancels its other reminders',
      () async {
    await NotificationActions.record(
        NotificationService.actionMarkDone, 'item:item-1');
    await actions.applyPending();

    expect((await item()).status, 'completed');
    final cancelled = pluginCalls
        .where((c) => c.method == 'cancel')
        .map((c) => (c.arguments as Map)['id']);
    expect(cancelled, contains(NotificationIds.forReminder('row-1')));
  });

  test('SNOOZE 30M reminds again 30 minutes after the press', () async {
    final pressedAt = DateTime.now().subtract(const Duration(minutes: 5));
    await NotificationActions.record(
        NotificationService.actionSnooze30m, 'item:item-1',
        pressedAt: pressedAt);
    await actions.applyPending();

    expect(
        (await item()).fireAt,
        pressedAt.add(const Duration(minutes: 30)).millisecondsSinceEpoch);
    expect(pluginCalls.map((c) => c.method), contains('zonedSchedule'));
  });

  test('a press is applied only once', () async {
    await NotificationActions.record(
        NotificationService.actionMarkDone, 'item:item-1');
    await actions.applyPending();
    await ItemDao(db).updateStatus('item-1', 'pending');

    await actions.applyPending();

    expect((await item()).status, 'pending');
  });

  test('finds presses that another isolate stored', () async {
    // This isolate has already cached the preferences without the press.
    final prefs = await SharedPreferences.getInstance();
    await NotificationActions.record(
        NotificationService.actionMarkDone, 'item:item-1');
    final onDisk = Map<String, Object>.of(storedPrefs);
    await prefs.clear();
    storedPrefs
      ..clear()
      ..addAll(onDisk);

    await actions.applyPending();

    expect((await item()).status, 'completed');
  });

  test('ignores buttons on notifications that are not about an item',
      () async {
    for (final payload in ['route:/briefing', 'item:', 'item:../x y', null]) {
      await NotificationActions.record(
          NotificationService.actionMarkDone, payload);
    }

    expect(storedPrefs, isEmpty);
  });

  test('skips an item that no longer exists and applies the rest', () async {
    await NotificationActions.record(
        NotificationService.actionSnooze30m, 'item:gone');
    await NotificationActions.record(
        NotificationService.actionMarkDone, 'item:item-1');

    await actions.applyPending();

    expect((await item()).status, 'completed');
    expect(storedPrefs, isEmpty);
  });
}
