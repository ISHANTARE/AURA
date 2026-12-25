import 'dart:convert';
import 'dart:io';

import 'package:aura/core/version.dart';
import 'package:flutter_test/flutter_test.dart';

/// Checks on the project files themselves. Nothing in the Dart code can notice
/// when these are wrong, yet each one breaks the shipped app.
void main() {
  const main = 'android/app/src/main';
  final manifest = File('$main/AndroidManifest.xml').readAsStringSync();

  String component(String kind, String name) =>
      RegExp('<$kind\\s[^>]*android:name="$name"[^>]*>')
          .firstMatch(manifest)
          ?.group(0) ??
      fail('$name is not in the manifest');

  test('every Android XML file is valid UTF-8', () {
    for (final file in Directory('android/app/src')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => f.path.endsWith('.xml'))) {
      expect(() => utf8.decode(file.readAsBytesSync()), returnsNormally,
          reason: '${file.path}: aapt rejects it and the build fails');
    }
  });

  test('every class named in the manifest exists', () {
    for (final match
        in RegExp(r'android:name="\.([\w.]+)"').allMatches(manifest)) {
      final path = match[1]!.replaceAll('.', '/');
      expect(File('$main/kotlin/com/aura/aura/$path.kt').existsSync(), isTrue,
          reason: '$path does not exist');
    }
  });

  test('only what other apps have to reach is open to them', () {
    final open = RegExp(r'<(?:activity|service|receiver|provider)\s[^>]*>')
        .allMatches(manifest)
        .map((m) => m[0]!)
        .where((tag) => tag.contains('android:exported="true"'))
        .map((tag) => RegExp(r'android:name="([\w.]+)"').firstMatch(tag)![1]);
    expect(open, {
      '.MainActivity',
      '.share.ShareActivity',
      '.capture.CaptureTileService',
    });
    expect(component('service', '.capture.CaptureTileService'),
        contains('BIND_QUICK_SETTINGS_TILE'));
  });

  test('every share opens a page of its own', () {
    // Android would only bring an earlier page to the front, with the old text.
    final share = component('activity', '.share.ShareActivity');
    expect(share, contains('android:documentLaunchMode="always"'));
    // Or a page that was left for a moment could never be reached again.
    expect(share, isNot(contains('excludeFromRecents')));
    // One that is finished would open again from there and save a second copy.
    expect(share, contains('android:autoRemoveFromRecents="true"'));
  });

  test('the log of the phone never gets the text of an error', () {
    // It can hold what the user wrote. Only `logFailure` notes one.
    for (final file in Directory('$main/kotlin')
        .listSync(recursive: true)
        .whereType<File>()
        .where((f) => !f.path.endsWith('LogFailure.kt'))) {
      expect(file.readAsStringSync(),
          isNot(contains(RegExp(r'Log\.\w\([^)]*,\s*(e|reason)\)'))),
          reason: file.path);
    }
  });

  test('alarms come back after a restart, an update and a new time zone', () {
    final receiver = RegExp(r'SystemEventReceiver"[\s\S]*?</receiver>')
        .stringMatch(manifest);
    for (final event in [
      'BOOT_COMPLETED',
      'LOCKED_BOOT_COMPLETED',
      'MY_PACKAGE_REPLACED',
      'TIME_SET',
      'TIMEZONE_CHANGED',
    ]) {
      expect(receiver, contains('android.intent.action.$event'));
    }
  });

  test('an alarm can be stopped however the phone is held', () {
    for (final folder in ['layout', 'layout-land']) {
      final layout =
          File('$main/res/$folder/activity_alarm.xml').readAsStringSync();
      for (final id in ['title', 'snooze', 'stop']) {
        expect(layout, contains('"@+id/$id"'), reason: folder);
      }
      expect(layout.indexOf('</ScrollView>'),
          lessThan(layout.indexOf('"@+id/stop"')),
          reason: 'the button must not scroll away');
    }
  });

  test('an alarm has a sound of its own if the phone has none', () {
    final sound = File('$main/res/raw/alarm.ogg').readAsBytesSync();
    expect(ascii.decode(sound.take(4).toList()), 'OggS');
    expect(
        File('$main/kotlin/com/aura/aura/alerts/AlarmRingService.kt')
            .readAsStringSync(),
        contains('R.raw.alarm'));
  });

  test('phones that Flutter cannot run on are not offered the app', () {
    // ML Kit brings a library for them, and Google Play goes by that.
    expect(File('android/app/build.gradle.kts').readAsStringSync(),
        contains('"lib/x86/**"'));
  });

  test('a hardware keyboard does not lay a shade over the app', () {
    final styles = [
      for (final folder in ['values', 'values-v31'])
        File('$main/res/$folder/styles.xml').readAsStringSync(),
    ].join();
    for (final name in ['LaunchTheme', 'NormalTheme', 'SheetTheme']) {
      final themes =
          RegExp('<style name="$name" parent="(.*?)"').allMatches(styles);
      expect(themes, isNotEmpty);
      for (final theme in themes) {
        expect(theme[1], '@style/FlutterTheme');
      }
    }
    expect(styles, contains('"android:defaultFocusHighlightEnabled">false<'));
  });

  test('backups leave out the API keys', () {
    for (final rules in ['data_extraction_rules', 'backup_rules']) {
      expect(manifest, contains('"@xml/$rules"'));
      final parts = File('$main/res/xml/$rules.xml')
          .readAsStringSync()
          .split(RegExp('</cloud-backup>|</device-transfer>'))
          .where((part) => part.contains('<exclude'));
      expect(parts, isNotEmpty);
      for (final part in parts) {
        expect(part, contains('path="FlutterSecureStorage.xml"'));
      }
    }
  });

  test('the Dart functions that Android starts exist', () {
    final dart = File('lib/main.dart').readAsStringSync();
    for (final (file, name) in [
      ('capture/CaptureActivity', 'captureMain'),
      ('share/ShareActivity', 'shareMain'),
      ('alerts/BackgroundWork', 'backgroundMain'),
    ]) {
      final kotlin =
          File('$main/kotlin/com/aura/aura/$file.kt').readAsStringSync();
      expect(kotlin, contains('"$name"'));
      expect(
          RegExp("@pragma\\('vm:entry-point'\\)\\nFuture<void> $name\\(")
              .hasMatch(dart),
          isTrue,
          reason: 'a release build would remove $name');
    }
  });

  test('Settings show the version of this build', () {
    expect(File('pubspec.yaml').readAsStringSync(),
        contains('version: $appVersion+'));
  });
}
