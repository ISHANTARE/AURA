import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Checks on the Android project files themselves. Nothing in the Dart suite
/// can notice when these are wrong, yet each one breaks the shipped app.
void main() {
  final androidSource = Directory('android/app/src');

  test('every Android XML file is valid UTF-8', () {
    final invalid = <String>[];
    for (final file in androidSource
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.xml'))) {
      try {
        utf8.decode(file.readAsBytesSync());
      } on FormatException {
        invalid.add(file.path);
      }
    }
    expect(invalid, isEmpty, reason: 'aapt rejects these and the build fails');
  });

  group('main manifest', () {
    late String manifest;

    setUp(() {
      manifest =
          File('android/app/src/main/AndroidManifest.xml').readAsStringSync();
    });

    test('backups leave out the API keys', () {
      for (final rules in ['data_extraction_rules', 'backup_rules']) {
        expect(manifest, contains('"@xml/$rules"'));
        final content = File('android/app/src/main/res/xml/$rules.xml')
            .readAsStringSync()
            .split(RegExp('</cloud-backup>|</device-transfer>'));
        for (final part in content.where((p) => p.contains('<exclude'))) {
          expect(part, contains('path="FlutterSecureStorage.xml"'));
        }
      }
    });

    // flutter_local_notifications does not declare these itself. Without them
    // Android silently drops every scheduled notification and button press.
    for (final receiver in [
      'ScheduledNotificationReceiver',
      'ScheduledNotificationBootReceiver',
      'ActionBroadcastReceiver',
    ]) {
      test('declares $receiver as a private receiver', () {
        final declaration = RegExp(
          '<receiver[^>]*android:name="com.dexterous.flutterlocalnotifications.$receiver"[^>]*>',
        ).firstMatch(manifest);

        expect(declaration, isNotNull);
        expect(declaration!.group(0), contains('android:exported="false"'));
      });
    }

    test('restores scheduled notifications after a restart and an app update',
        () {
      final bootReceiver = RegExp(
        r'ScheduledNotificationBootReceiver"[\s\S]*?</receiver>',
      ).firstMatch(manifest)?.group(0);

      expect(bootReceiver, contains('android.intent.action.BOOT_COMPLETED'));
      expect(
          bootReceiver, contains('android.intent.action.MY_PACKAGE_REPLACED'));
    });
  });
}
