import 'dart:convert';
import 'dart:ui' show DartPluginRegistrant;

import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart'
    show NotificationResponse;
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../database/app_database.dart';
import '../../data/services/notification_service.dart';
import 'reminder_scheduling_service.dart';

/// Entry point for buttons pressed on a notification.
///
/// Android runs this in a separate isolate, with or without the app open. The
/// press is stored first, so if applying it here fails, the app applies it the
/// next time it is opened.
@pragma('vm:entry-point')
Future<void> onNotificationAction(NotificationResponse response) async {
  DartPluginRegistrant.ensureInitialized();
  AppDatabase? db;
  try {
    await NotificationActions.record(response.actionId, response.payload);
    db = AppDatabase();
    await NotificationActions(db: db).applyPending();
  } catch (e, st) {
    debugPrint('Notification action failed: $e\n$st');
  } finally {
    await db?.close();
  }
}

/// Records and applies the MARK DONE and SNOOZE 30M buttons.
class NotificationActions {
  static const String _queueKey = 'pending_bg_actions';
  static const Duration _snoozeFor = Duration(minutes: 30);

  /// Item IDs pass through storage outside the database, so check their shape.
  static final RegExp _itemPayload = RegExp(r'^item:([a-zA-Z0-9_\-]{1,64})$');

  final ItemDao _items;
  final ReminderSchedulingService _scheduling;

  NotificationActions({
    required AppDatabase db,
    ReminderSchedulingService? scheduling,
  })  : _items = ItemDao(db),
        _scheduling = scheduling ?? ReminderSchedulingService(db: db);

  /// Stores a button press. Notifications that are not about an item, such as
  /// the briefing, are ignored.
  static Future<void> record(
    String? actionId,
    String? payload, {
    DateTime? pressedAt,
  }) async {
    final itemId = _itemPayload.firstMatch(payload ?? '')?.group(1);
    if (actionId == null || itemId == null) return;

    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    await prefs.setStringList(_queueKey, [
      ...?prefs.getStringList(_queueKey),
      jsonEncode({
        'action': actionId,
        'itemId': itemId,
        'pressedAt': (pressedAt ?? DateTime.now()).millisecondsSinceEpoch,
      }),
    ]);
  }

  /// Applies every stored press. One that fails stays stored for a later try.
  Future<void> applyPending() async {
    final prefs = await SharedPreferences.getInstance();
    // The press was stored by another isolate, which this one's cache misses.
    await prefs.reload();

    for (final entry in prefs.getStringList(_queueKey) ?? const <String>[]) {
      try {
        await _apply(entry);
      } on FormatException catch (e) {
        debugPrint('Dropping unreadable notification action: $e');
      } catch (e) {
        debugPrint('Notification action will be retried: $e');
        continue;
      }
      await _remove(prefs, entry);
    }
  }

  Future<void> _apply(String entry) async {
    final press = jsonDecode(entry);
    if (press
        case {
          'action': final String action,
          'itemId': final String itemId,
          'pressedAt': final int pressedAt,
        }) {
      final item = await _items.getById(itemId);
      if (item == null || item.deletedAt != null) return;

      switch (action) {
        case NotificationService.actionMarkDone:
          await _items.updateStatus(itemId, 'completed');
          await _scheduling.cancelForItem(itemId);
        case NotificationService.actionSnooze30m:
          await _scheduling.snooze(
            item: item,
            target: DateTime.fromMillisecondsSinceEpoch(pressedAt)
                .add(_snoozeFor),
          );
      }
    }
  }

  static Future<void> _remove(SharedPreferences prefs, String entry) async {
    await prefs.reload();
    final left = [...?prefs.getStringList(_queueKey)]..remove(entry);
    if (left.isEmpty) {
      await prefs.remove(_queueKey);
    } else {
      await prefs.setStringList(_queueKey, left);
    }
  }
}
