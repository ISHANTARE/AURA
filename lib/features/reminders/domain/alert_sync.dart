import 'package:drift/drift.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/log.dart';
import '../../../core/time/time_text.dart';
import '../../../database/app_database.dart';
import '../../items/domain/item_service.dart';
import '../../items/domain/item_time.dart';
import '../data/alerts_channel.dart';
import 'alert_planner.dart';

/// Keeps the alerts on the phone equal to what the items ask for.
///
/// It always sends the complete list, so a missed call is repaired by the
/// next one.
class AlertSync {
  AlertSync(
    this._db, {
    AlertsChannel channel = const AlertsChannel(),
    DateTime Function() now = DateTime.now,
  })  : _channel = channel,
        _now = now;

  static const String keyBriefing = 'BRIEFING_ENABLED';
  static const String keyBriefingHour = 'BRIEFING_HOUR';
  static const String keyNudges = 'NUDGES_ENABLED';

  /// Written by the app, because background work cannot see the setting.
  static const String key24Hour = 'USE_24_HOUR';

  final AppDatabase _db;
  final AlertsChannel _channel;
  final DateTime Function() _now;

  Future<void> _last = Future.value();

  /// Plans again and hands the result to Android. [closed] are items whose
  /// notifications are no longer needed.
  Future<void> run([Set<String> closed = const {}]) => _queue(closed);

  Future<void> _queue(Set<String> closed, {DateTime? clockBefore}) {
    // One at a time, or an older plan could arrive last.
    final next = _last.then((_) => _run(closed, clockBefore));
    _last = next.then((_) {}, onError: (_) {});
    return next;
  }

  /// After all data is gone: no alert, notification or button press is left.
  Future<void> clear() async {
    // One that is still running must not bring the old ones back.
    await run();
    await _channel.clear();
  }

  Future<void> _run(Set<String> closed, DateTime? clockBefore) async {
    final now = _now();
    final prefs = await SharedPreferences.getInstance();
    final alerts = planAlerts(
      items: await _db.itemDao.getAllActive(),
      reminders: await _db.itemDao.getAllReminders(),
      now: clockBefore ?? now,
      moment: now,
      text: TimeText(use24Hour: prefs.getBool(key24Hour) ?? true),
      preferences: AlertPreferences(
        briefing: prefs.getBool(keyBriefing) ?? true,
        briefingHour: prefs.getInt(keyBriefingHour) ?? 7,
        nudges: prefs.getBool(keyNudges) ?? true,
      ),
    );
    await _channel.replaceAll(alerts, closed: closed);
  }

  /// Brings in what happened while nothing of AURA ran.
  ///
  /// The buttons come first: they name the times from before a journey. A step
  /// that fails does not stop the others.
  Future<void> catchUp(ItemService items) async {
    for (final (what, step) in [
      ('Notification buttons', () => applyActions(items)),
      ('The time zone', followTimeZone),
      ('The alerts', run),
    ]) {
      try {
        await step();
      } catch (e, stack) {
        logFailure('$what could not be brought in', e, stack);
      }
    }
  }

  /// Saves what the user pressed on notifications.
  Future<void> applyActions(ItemService items) async {
    final actions = await _channel.pendingActions();
    final saved = <String>[];
    for (final action in actions) {
      try {
        switch (action.type) {
          case 'done':
            await items.complete(action.itemId, occurrence: action.dueAt);
          case 'snooze':
            await items.snooze(action.itemId, action.until ?? _now(),
                due: action.dueAt);
        }
        saved.add(action.id);
      } on ItemGone {
        saved.add(action.id);
      } catch (e) {
        // Kept, and tried again the next time.
        logFailure('A notification button could not be saved', e);
      }
    }
    if (saved.isNotEmpty) await _channel.confirmActions(saved);
  }

  /// After a journey, 7 o'clock should still mean 7 o'clock.
  Future<void> followTimeZone() async {
    final now = _now();
    final items = await _db.itemDao.getAllActive();
    final columns = <(Item, String, int)>[
      for (final item in items)
        for (final (name, ms) in [
          ('fire_at', item.fireAt),
          ('deadline', item.deadline),
          ('start_time', item.startTime),
          ('end_time', item.endTime),
          ('snoozed_due', item.snoozedDue),
        ])
          if (ms != null) (item, name, ms),
    ];
    final moved = await _channel.followTimeZone([
      for (final c in columns) DateTime.fromMillisecondsSinceEpoch(c.$3),
      now,
    ]);
    if (moved == null) return;
    await _db.transaction(() async {
      for (final (i, (item, column, before)) in columns.indexed) {
        var after = moved.times[i];
        // An alarm that has rung must not come up again an hour later.
        if (column == 'fire_at' &&
            item.recurrence == null &&
            before <= now.millisecondsSinceEpoch &&
            after.isAfter(now)) {
          after = DateTime(
              after.year, after.month, after.day - 1, after.hour, after.minute);
        }
        // Only what is still as it was. Another part of the app may be moving
        // the same times at this moment.
        await _db.customUpdate(
          'UPDATE items SET $column = ? WHERE id = ? AND $column = ?',
          variables: [
            Variable(after.millisecondsSinceEpoch),
            Variable(item.id),
            Variable(before),
          ],
          updates: {_db.items},
        );
      }
    });
    // Only now, or a failure would lose the move for good.
    await _channel.confirmTimeZone(moved.zone);
    // Further east the clock skips some hours. What lay in them is late now,
    // but not lost.
    final clockBefore = moved.times.last;
    await _queue(const {},
        clockBefore: clockBefore.isBefore(now) ? clockBefore : null);
  }
}
