import 'package:aura/app.dart';
import 'package:aura/core/theme/app_icons.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

/// What Android does not allow is said where it matters, and can be changed
/// from there.
void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  testWidgets('Home says when Android stops AURA in the background',
      (tester) async {
    phone.alerts.status['background'] = false;
    await openApp(tester, phone, const AuraApp());
    expect(find.text('Reminders may not come'), findsOneWidget);
    await tap(tester, 'Allow');
    expect(phone.alerts.opened, ['app']);
    await closeApp(tester);
  });

  testWidgets('the first start does not doubt what it shows as allowed',
      (tester) async {
    phone.alerts.status['background'] = false;
    await openApp(tester, phone, const AuraApp(), prefs: {});
    await tap(tester, 'Continue');
    expect(find.text('Allowed'), findsNWidgets(2));
    expect(find.text('Continue without'), findsNothing);
    await closeApp(tester);
  });

  testWidgets('the first alarm asks for the exact time, the second does not',
      (tester) async {
    phone.alerts.status['exactAlarms'] = false;
    final db = await openApp(tester, phone, const AuraApp());
    await tap(tester, 'Alarms');

    Future<void> addAlarm() async {
      await tap(tester, find.byIcon(AppIcons.add).last);
      await tap(tester, 'Tap to choose the time');
      await tap(tester, 'OK');
      await tap(tester, 'Save');
    }

    await addAlarm();
    expect(find.text('Let alarms ring on time?'), findsOneWidget);
    await tap(tester, 'Open settings');
    expect(phone.alerts.opened, ['exactAlarms']);
    await addAlarm();
    expect(find.text('Let alarms ring on time?'), findsNothing);
    expect(await db.itemDao.getAllActive(), hasLength(2));
    await closeApp(tester);
  });

  testWidgets('a task does not ask for it', (tester) async {
    phone.alerts.status['exactAlarms'] = false;
    await openApp(tester, phone, const AuraApp());
    await tap(tester, find.byTooltip('New task'));
    await tester.enterText(find.byType(TextField).first, 'Call');
    await tap(tester, 'Time');
    await tap(tester, 'OK');
    await tap(tester, 'Save');
    expect(find.text('Let alarms ring on time?'), findsNothing);
    await closeApp(tester);
  });
}
