import 'package:flutter/services.dart';

import '../domain/alert.dart';

/// Whether the phone lets AURA remind on time.
class AlertStatus {
  const AlertStatus({
    required this.notifications,
    required this.exactAlarms,
    required this.fullScreen,
    required this.unrestrictedBattery,
  });

  /// Notifications are allowed at all.
  final bool notifications;

  /// Reminders can come at the exact minute.
  final bool exactAlarms;

  /// Alarms can open over the lock screen.
  final bool fullScreen;

  /// Battery saving does not hold AURA back.
  final bool unrestrictedBattery;

  /// What has to be allowed for reminders to be reliable.
  bool get isReady => notifications && exactAlarms;
}

/// A button that was pressed on a notification while the app may have been
/// closed.
class AlertAction {
  const AlertAction({
    required this.id,
    required this.type,
    required this.itemId,
    this.dueAt,
    this.until,
  });

  factory AlertAction.fromMap(Map<Object?, Object?> map) => AlertAction(
        id: map['id']! as String,
        type: map['type']! as String,
        itemId: map['itemId']! as String,
        dueAt: _time(map['dueAt']),
        until: _time(map['until']),
      );

  final String id;

  /// 'done' or 'snooze'.
  final String type;
  final String itemId;

  /// The occurrence that the notification was about.
  final DateTime? dueAt;

  /// When a snoozed alert comes back. Android has already set it.
  final DateTime? until;

  static DateTime? _time(Object? ms) =>
      ms is int ? DateTime.fromMillisecondsSinceEpoch(ms) : null;
}

/// The settings pages of Android that matter for alerts.
enum AlertSettingsPage {
  notifications,
  exactAlarms,
  fullScreen,
  battery,
  reminderSound,
}

/// The connection to the alarm scheduler in `android/.../alerts/`.
class AlertsChannel {
  const AlertsChannel();

  static const MethodChannel channel = MethodChannel('aura/alerts');

  /// Makes [alerts] the complete list that Android keeps, and removes shown
  /// notifications of the items [closed].
  Future<void> replaceAll(List<Alert> alerts,
          {Set<String> closed = const {}}) =>
      channel.invokeMethod('replaceAll', {
        'alerts': [for (final alert in alerts) alert.toMap()],
        'closed': closed.toList(),
      });

  /// Button presses that are not in the database yet.
  Future<List<AlertAction>> pendingActions() async {
    final list =
        await channel.invokeListMethod<Map<Object?, Object?>>('pendingActions');
    return [for (final map in list ?? const []) AlertAction.fromMap(map)];
  }

  Future<void> confirmActions(Iterable<String> ids) =>
      channel.invokeMethod('confirmActions', ids.toList());

  Future<AlertStatus> status() async {
    final map = await channel.invokeMapMethod<String, bool>('status') ?? {};
    return AlertStatus(
      notifications: map['notifications'] ?? true,
      exactAlarms: map['exactAlarms'] ?? true,
      fullScreen: map['fullScreen'] ?? true,
      unrestrictedBattery: map['unrestrictedBattery'] ?? true,
    );
  }

  Future<void> openSettings(AlertSettingsPage page) =>
      channel.invokeMethod('openSettings', page.name);

  /// If the time zone has changed since the last call, returns the same clock
  /// times in the new zone. Otherwise null.
  Future<List<DateTime>?> followTimeZone(List<DateTime> times) async {
    final list = await channel.invokeListMethod<int>(
        'followTimeZone', [for (final t in times) t.millisecondsSinceEpoch]);
    return list?.map(DateTime.fromMillisecondsSinceEpoch).toList();
  }
}
