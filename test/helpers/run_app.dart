import 'package:aura/core/providers.dart';
import 'package:aura/core/settings/app_settings.dart';
import 'package:aura/database/app_database.dart';
import 'package:drift/drift.dart' show driftRuntimeOptions;
import 'package:drift/native.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'fake_phone.dart';

/// Shows [app] on a phone with an empty database, and closes it after the test.
Future<AppDatabase> openApp(
  WidgetTester tester,
  FakePhone phone,
  Widget app, {
  Map<String, Object> prefs = const {'onboarding_complete': true},
  Size size = const Size(411, 890),
  double textScale = 1,
  Future<void> Function(AppDatabase db)? fill,
  List<Override> overrides = const [],
}) async {
  driftRuntimeOptions.dontWarnAboutMultipleDatabases = true;
  tester.view
    ..physicalSize = size * 3
    ..devicePixelRatio = 3;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearAllTestValues);

  phone.install(prefs: prefs);
  final db = AppDatabase.forTesting(NativeDatabase.memory());
  if (fill != null) await fill(db);
  await tester.pumpWidget(ProviderScope(
    overrides: [
      prefsProvider.overrideWithValue(await SharedPreferences.getInstance()),
      databaseProvider.overrideWithValue(db),
      ...overrides,
    ],
    child: app,
  ));
  await settle(tester);
  return db;
}

/// Lets timers and streams of the app end. Has to be the last line of a test.
Future<void> closeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 10));
}

/// Lets the database answer and animations run. Unlike `pumpAndSettle`, this
/// also ends if something on the screen moves all the time.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 12; i++) {
    await tester.pump(const Duration(milliseconds: 60));
  }
}

/// Types a time into the open time picker and closes it. The page behind has
/// text fields, too.
Future<void> chooseTime(WidgetTester tester, int hour, int minute) async {
  Finder inPicker(Finder finder) =>
      find.descendant(of: find.byType(TimePickerDialog), matching: finder);
  await tap(tester, inPicker(find.byIcon(Icons.keyboard_outlined)));
  final half = inPicker(find.text(hour < 12 ? 'AM' : 'PM'));
  final hasHalves = half.evaluate().isNotEmpty;
  if (hasHalves) await tap(tester, half);
  final fields = inPicker(find.byType(TextField));
  await tester.enterText(
      fields.first, '${hasHalves ? (hour + 11) % 12 + 1 : hour}');
  await tester.enterText(fields.last, '$minute'.padLeft(2, '0'));
  await tap(tester, inPicker(find.text('OK')));
}

/// Finds what is written, also if it is shown in capitals.
Finder written(String text) => find.byWidgetPredicate(
    (w) => w is Text && (w.data == text || w.semanticsLabel == text));

/// The same, and buttons and tabs that only show their name on a long press.
Finder named(String text) => find.byWidgetPredicate((w) =>
    w is Tooltip && w.message == text ||
    w is Text && (w.data == text || w.semanticsLabel == text));

/// Taps a text, an icon or anything else that [what] finds, and scrolls to it
/// if necessary.
Future<void> tap(WidgetTester tester, Object what) async {
  final finder = switch (what) {
    final Finder f => f,
    final IconData i => find.byIcon(i),
    final text => named('$text'),
  };
  final middle = tester.getCenter(find.byType(MaterialApp));
  for (final (step, times) in const [(400.0, 8), (-200.0, 40)]) {
    for (var i = 0; i < times && finder.evaluate().isEmpty; i++) {
      await tester.dragFrom(middle, Offset(0, step));
      await tester.pump(const Duration(milliseconds: 50));
    }
  }
  expect(finder, findsWidgets);
  await tester.ensureVisible(finder.last);
  await settle(tester);
  await tester.tap(finder.last);
  await settle(tester);
}
