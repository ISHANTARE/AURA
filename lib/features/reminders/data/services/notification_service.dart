import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

import '../../../../core/constants/colors.dart';

/// Top-level background notification response handler
@pragma('vm:entry-point')
void notificationTapBackground(NotificationResponse response) async {
  final actionId = response.actionId;
  final payload = response.payload;
  if (payload == null || payload.isEmpty) return;

  try {
    final prefs = await SharedPreferences.getInstance();
    final actions = prefs.getStringList('pending_bg_actions') ?? <String>[];
    if (actionId == NotificationService.actionMarkDone) {
      actions.add('MARK_DONE:');
      await prefs.setStringList('pending_bg_actions', actions);
    } else if (actionId == NotificationService.actionSnooze30m) {
      actions.add('SNOOZE_30M:');
      await prefs.setStringList('pending_bg_actions', actions);
    }
  } catch (e) {
    debugPrint('Background notification action error: $e');
  }
}

/// Central Notification Service for AURA.
/// Configures high-importance Android channels, timezone scheduling, and notification action handlers.
class NotificationService {
  static final NotificationService _instance = NotificationService._internal();
  factory NotificationService() => _instance;
  NotificationService._internal();

  final FlutterLocalNotificationsPlugin _notificationsPlugin =
      FlutterLocalNotificationsPlugin();

  static const String channelId = 'aura_reminders_v2';
  static const String channelName = 'AURA Reminders & Notifications';
  static const String channelDescription =
      'High priority reminders, event alerts, and DND replay summaries.';

  static const String alarmChannelId = 'aura_alarms_v2';
  static const String alarmChannelName = 'AURA Alarms';
  static const String alarmChannelDescription =
      'Ringing time-of-day alarms from AURA.';

  static const String actionMarkDone = 'ACTION_MARK_DONE';
  static const String actionSnooze30m = 'ACTION_SNOOZE_30M';
  static const String actionSnooze1h = 'ACTION_SNOOZE_1H';

  final _selectNotificationSubject = StreamController<String?>.broadcast();
  Stream<String?> get selectNotificationStream => _selectNotificationSubject.stream;

  bool _initialized = false;

  /// Guarantees the timezone database is usable even if [initialize] has not
  /// completed yet — `tz.local` otherwise throws LateInitializationError.
  void _ensureTz() {
    try {
      tz.local;
    } catch (_) {
      tz.initializeTimeZones();
      tz.setLocalLocation(tz.UTC);
    }
  }

  /// Initialize local notifications and timezone data.
  Future<void> initialize({
    void Function(NotificationResponse)? onNotificationTap,
    void Function(NotificationResponse)? onBackgroundNotificationAction,
  }) async {
    if (_initialized) return;

    // 1. Initialize timezones and set device local timezone
    tz.initializeTimeZones();
    try {
      final String timeZoneName = await FlutterTimezone.getLocalTimezone();
      tz.setLocalLocation(tz.getLocation(timeZoneName));
    } catch (e) {
      // Fallback to UTC — log loudly: every schedule would otherwise fire at
      // the wrong wall-clock time with no other trace.
      debugPrint('NotificationService: timezone lookup failed, '
          'falling back to UTC (notifications may be offset): $e');
    }

    // 2. Android settings with app launcher icon
    const androidSettings = AndroidInitializationSettings('@mipmap/ic_launcher');

    // 3. iOS / macOS settings
    const darwinSettings = DarwinInitializationSettings(
      requestAlertPermission: true,
      requestBadgePermission: true,
      requestSoundPermission: true,
    );

    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: darwinSettings,
    );

    // 4. Initialize plugin with tap callbacks
    await _notificationsPlugin.initialize(
      initSettings,
      onDidReceiveNotificationResponse: (response) {
        if (onNotificationTap != null) {
          onNotificationTap(response);
        }
        final payload = response.payload;
        if (payload != null && payload.isNotEmpty) {
          _selectNotificationSubject.add(payload);
        }
      },
      onDidReceiveBackgroundNotificationResponse:
          onBackgroundNotificationAction ?? notificationTapBackground,
    );

    // 5. Create Android High Importance Channels
    final androidImpl = _notificationsPlugin
        .resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();

    if (androidImpl != null) {
      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          channelId,
          channelName,
          description: channelDescription,
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
          showBadge: true,
        ),
      );

      await androidImpl.createNotificationChannel(
        const AndroidNotificationChannel(
          alarmChannelId,
          alarmChannelName,
          description: alarmChannelDescription,
          importance: Importance.max,
          playSound: true,
          enableVibration: true,
          audioAttributesUsage: AudioAttributesUsage.alarm,
        ),
      );
    }

    _initialized = true;
  }

  /// Request permissions for Android 13+ (POST_NOTIFICATIONS) & exact alarms.
  ///
  /// Returns whether NOTIFICATIONS were granted. Exact-alarm denial is not a
  /// failure — callers fall back to inexact scheduling via [alarmCapability].
  Future<bool> requestPermissions() async {
    try {
      final androidImplementation = _notificationsPlugin
          .resolvePlatformSpecificImplementation<
              AndroidFlutterLocalNotificationsPlugin>();

      if (androidImplementation != null) {
        final notificationsGranted =
            await androidImplementation.requestNotificationsPermission();
        try {
          await androidImplementation.requestExactAlarmsPermission();
        } catch (e) {
          debugPrint('NotificationService: exact-alarm request failed: $e');
        }
        return notificationsGranted ?? false;
      }
      return true; // Non-Android platforms.
    } catch (e) {
      debugPrint('NotificationService: requestPermissions failed: $e');
      return false;
    }
  }

  /// Snapshot of what the OS currently allows for scheduling.
  ///
  /// Overridable probe for tests: set [canScheduleExactAlarmsProbe] to skip
  /// the platform call.
  Future<bool> Function()? canScheduleExactAlarmsProbe;

  /// Probe whether exact alarms can currently be scheduled. Fails open on
  /// older devices where the API is unavailable (previous behavior was to
  /// always attempt exact).
  Future<bool> _canScheduleExact() async {
    final probe = canScheduleExactAlarmsProbe;
    if (probe != null) return probe();

    try {
      // permission_handler exposes the Android 12+ exact-alarm policy state
      // reliably across plugin versions. Pre-Android-12 devices report it as
      // implicitly granted.
      final status = await Permission.scheduleExactAlarm.status;
      return status.isGranted;
    } catch (_) {
      return true; // Non-Android or probe unavailable — attempt exact.
    }
  }

  /// Resolve the effective scheduling capability before scheduling a batch.
  Future<AlarmCapability> alarmCapability() async {
    return AlarmCapability(exactAlarmsAllowed: await _canScheduleExact());
  }

  /// Schedule a reminder-channel notification using local timezone.
  ///
  /// Past times fire immediately as a "missed" alert (never silently dropped).
  /// When [useExact] is false the schedule degrades to
  /// [AndroidScheduleMode.inexactAllowWhileIdle] instead of throwing on
  /// Android 14+ with revoked exact-alarm permission.
  Future<void> scheduleNotification({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
    String? payload,
    List<AndroidNotificationAction>? actions,
    String? soundUri,
    bool useExact = true,
    bool missedFire = false,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    _ensureTz();
    final tzScheduledDate = tz.TZDateTime.from(scheduledDate, tz.local);

    // If scheduled time is in the past, fire immediately
    if (tzScheduledDate.isBefore(tz.TZDateTime.now(tz.local))) {
      await showInstantNotification(
        id: id,
        title: missedFire ? 'Missed: $title' : title,
        body: body,
        payload: payload,
        soundUri: soundUri,
        actions: actions,
      );
      return;
    }

    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.max,
      priority: Priority.high,
      color: AuraColors.accentLime,
      sound: soundUri != null && soundUri.isNotEmpty
          ? UriAndroidNotificationSound(soundUri)
          : null,
      playSound: true,
      actions: actions ?? defaultActions(),
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _notificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tzScheduledDate,
      details,
      androidScheduleMode: useExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: matchDateTimeComponents,
      payload: payload,
    );
  }

  /// Schedule an ALARM-channel notification (loud ringing, full-screen
  /// intent, alarm audio usage).
  ///
  /// Unlike reminders, a past alarm time still fires immediately through the
  /// alarm channel — dropping it silently made users miss real events while
  /// believing AURA had them covered.
  Future<void> scheduleAlarm({
    required int id,
    required String title,
    required String body,
    required DateTime scheduledDate,
    String? payload,
    String? soundUri,
    bool useExact = true,
    DateTimeComponents? matchDateTimeComponents,
  }) async {
    _ensureTz();
    final tzScheduledDate = tz.TZDateTime.from(scheduledDate, tz.local);

    if (tzScheduledDate.isBefore(tz.TZDateTime.now(tz.local))) {
      await showInstantAlarmNotification(id: id, title: title, body: body);
      return;
    }

    final androidDetails = _alarmAndroidDetails(soundUri: soundUri);

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
      interruptionLevel: InterruptionLevel.timeSensitive,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _notificationsPlugin.zonedSchedule(
      id,
      title,
      body,
      tzScheduledDate,
      details,
      androidScheduleMode: useExact
          ? AndroidScheduleMode.exactAllowWhileIdle
          : AndroidScheduleMode.inexactAllowWhileIdle,
      uiLocalNotificationDateInterpretation:
          UILocalNotificationDateInterpretation.absoluteTime,
      matchDateTimeComponents: matchDateTimeComponents,
      payload: payload,
    );
  }

  AndroidNotificationDetails _alarmAndroidDetails({String? soundUri}) {
    return AndroidNotificationDetails(
      alarmChannelId,
      alarmChannelName,
      channelDescription: alarmChannelDescription,
      importance: Importance.max,
      priority: Priority.max,
      color: AuraColors.accentLime,
      audioAttributesUsage: AudioAttributesUsage.alarm,
      sound: soundUri != null && soundUri.isNotEmpty
          ? UriAndroidNotificationSound(soundUri)
          : null,
      playSound: true,
      fullScreenIntent: true,
      category: AndroidNotificationCategory.alarm,
      visibility: NotificationVisibility.public,
      ongoing: true,
      autoCancel: false,
    );
  }

  /// Fire an immediate notification through the ALARM channel (full-screen
  /// intent + alarm sound), used when an alarm's scheduled time already passed.
  Future<void> showInstantAlarmNotification({
    required int id,
    required String title,
    required String body,
    String? soundUri,
  }) async {
    final details = NotificationDetails(
      android: _alarmAndroidDetails(soundUri: soundUri),
      iOS: const DarwinNotificationDetails(
        presentAlert: true,
        presentBadge: true,
        presentSound: true,
        interruptionLevel: InterruptionLevel.timeSensitive,
      ),
    );

    await _notificationsPlugin.show(id, title, body, details);
  }

  /// Fire an instant notification.
  Future<void> showInstantNotification({
    required int id,
    required String title,
    required String body,
    String? payload,
    String? soundUri,
    List<AndroidNotificationAction>? actions,
  }) async {
    final androidDetails = AndroidNotificationDetails(
      channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.max,
      priority: Priority.high,
      color: AuraColors.accentLime,
      sound: soundUri != null && soundUri.isNotEmpty
          ? UriAndroidNotificationSound(soundUri)
          : null,
      playSound: true,
      actions: actions ?? defaultActions(),
    );

    const iosDetails = DarwinNotificationDetails(
      presentAlert: true,
      presentBadge: true,
      presentSound: true,
    );

    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _notificationsPlugin.show(
      id,
      title,
      body,
      details,
      payload: payload,
    );
  }

  /// Cancel a specific notification by ID
  Future<void> cancel(int id) async {
    await _notificationsPlugin.cancel(id);
  }

  /// Cancel all scheduled & active notifications
  Future<void> cancelAll() async {
    await _notificationsPlugin.cancelAll();
  }

  /// Default notification action buttons [MARK DONE] & [SNOOZE 30M]
  static List<AndroidNotificationAction> defaultActions() {
    return [
      const AndroidNotificationAction(
        actionMarkDone,
        'MARK DONE',
        showsUserInterface: false,
      ),
      const AndroidNotificationAction(
        actionSnooze30m,
        'SNOOZE 30M',
        showsUserInterface: false,
      ),
    ];
  }
}

/// OS scheduling capability snapshot used to decide exact vs inexact modes.
class AlarmCapability {
  final bool exactAlarmsAllowed;

  const AlarmCapability({required this.exactAlarmsAllowed});

  bool get usesInexactFallback => !exactAlarmsAllowed;
}
