import 'package:flutter/widgets.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

const _askedKey = 'NOTIFICATIONS_ASKED';

/// Asks for permission to notify when the user first saves something with a
/// time, because then the reason is clear. Android shows its question only
/// where it is needed. After a no, Home explains it instead of asking again.
Future<void> askForNotifications(BuildContext context) async {
  final prefs = await SharedPreferences.getInstance();
  if (prefs.getBool(_askedKey) ?? false) return;
  if (await Permission.notification.isGranted) return;
  await prefs.setBool(_askedKey, true);
  await Permission.notification.request();
}
