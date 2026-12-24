import 'package:flutter/services.dart';

import '../domain/alert.dart';

/// Whether the phone lets AURA remind on time.
class AlertStatus {
  const AlertStatus({
    required this.notifications,
    required this.exactAlarms,
    required this.fullScreen,
    required this.unrestrictedBattery,
    required this.background,
  });

  /// Notifications are allowed at all.
  final bool notifications;

  /// Reminders can come at the exact minute.
  final bool exactAlarms;

  /// Alarms can open over the lock screen.
  final bool fullScreen;

  /// Battery saving does not hold AURA back.
  final bool unrestrictedBattery;

  /// AURA may do anything while it is closed. The user can forbid that in the
  /// battery settings, and then only alarms come.
  final bool background;

  /// What has to be allowed for reminders to be reliable.
  bool get isReady => notifications && exactAlarms && background;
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
  app,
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

  /// Removes every alert, notification and pending button press.
  Future<void> clear() => channel.invokeMethod('clear');

  Future<AlertStatus> status() async {
    final map = await channel.invokeMapMethod<String, bool>('status') ?? {};
    return AlertStatus(
      notifications: map['notifications'] ?? true,
      exactAlarms: map['exactAlarms'] ?? true,
      fullScreen: map['fullScreen'] ?? true,
      unrestrictedBattery: map['unrestrictedBattery'] ?? true,
      background: map['background'] ?? true,
    );
  }

  /// Throws if this phone has no such page.
  Future<void> openSettings(AlertSettingsPage page) async {
    if (await channel.invokeMethod<bool>('openSettings', page.name) == false) {
      throw StateError('There is no settings page for ${page.name}');
    }
  }

  /// If the phone is in another time zone than the one that was confirmed
  /// last, returns it with the same clock times in it. Otherwise null.
  Future<({String zone, List<DateTime> times})?> followTimeZone(
      List<DateTime> times) async {
    final map = await channel.invokeMapMethod<String, Object?>(
        'followTimeZone', [for (final t in times) t.millisecondsSinceEpoch]);
    return map == null
        ? null
        : (
            zone: map['zone']! as String,
            times: [
              for (final ms in map['times']! as List)
                DateTime.fromMillisecondsSinceEpoch(ms as int),
            ],
          );
  }

  /// The times in the database are now those of [zone].
  Future<void> confirmTimeZone(String zone) =>
      channel.invokeMethod('confirmTimeZone', zone);
}
