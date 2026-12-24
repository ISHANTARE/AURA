import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../core/log.dart';
import '../../../core/widgets/feedback.dart';
import '../../../database/app_database.dart';
import '../../items/domain/item_time.dart';
import '../data/alerts_channel.dart';

const _askedKey = 'NOTIFICATIONS_ASKED';
const _askedExactKey = 'EXACT_ALARMS_ASKED';

/// Asks for what [item] needs to come on time, when the user first saves
/// something like it, because then the reason is clear. After a no, Home
/// explains it instead of asking again.
///
/// The item is saved already, so a question that fails must not stop anything.
Future<void> askForReminders(BuildContext context, Item item) async {
  if (!item.reminderMayCome) return;
  try {
    await _ask(context, item);
  } catch (e) {
    logFailure('Could not ask for reminders', e);
  }
}

Future<void> _ask(BuildContext context, Item item) async {
  final prefs = await SharedPreferences.getInstance();
  if (!(prefs.getBool(_askedKey) ?? false) &&
      !await Permission.notification.isGranted) {
    await prefs.setBool(_askedKey, true);
    // Android shows its question only where it is needed.
    await Permission.notification.request();
  }

  if (item.type != ItemType.alarm || (prefs.getBool(_askedExactKey) ?? false)) {
    return;
  }
  const alerts = AlertsChannel();
  if ((await alerts.status()).exactAlarms || !context.mounted) return;
  await prefs.setBool(_askedExactKey, true);
  if (!context.mounted) return;
  final open = await confirm(context,
      title: 'Let alarms ring on time?',
      text: 'Until you allow it, Android can hold an alarm back for up to an '
          'hour. Switch on “Alarms & reminders” for AURA.',
      action: 'Open settings',
      cancel: 'Not now');
  if (!open || !context.mounted) return;
  await attempt(
      context, () => alerts.openSettings(AlertSettingsPage.exactAlarms));
}
