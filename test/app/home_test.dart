import 'package:aura/app.dart';
import 'package:aura/core/navigation/pill_bar.dart';
import 'package:aura/database/app_database.dart';
import 'package:aura/features/capture/domain/capture_consent.dart';
import 'package:aura/features/home/presentation/home_cards.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  final now = DateTime.now();
  DateTime inDays(int days) => DateTime(now.year, now.month, now.day + days, 9);

  Future<void> fill(AppDatabase db) async {
    final items = ItemService(db, onChanged: (_) async {});
    Future<Item> add(String title,
            {DateTime? time, bool isImportant = false}) =>
        items.create(ItemDraft(
          type: ItemType.task,
          title: title,
          time: time,
          priority: isImportant ? ItemPriority.high : ItemPriority.medium,
        ));
    await add('Old bill', time: inDays(-3));
    await add('Passport', isImportant: true);
    await add('Tax', time: inDays(5), isImportant: true);
    await add('Milk');
    await items.complete((await add('Plants')).id);
  }

  Finder inUrgent(String text) => find.descendant(
      of: find.byType(UrgentAndSpeak), matching: find.text(text));

  testWidgets('Home counts the day and names what is urgent', (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: fill);
    DayCounts counts() => tester.widget(find.byType(DayCounts));
    expect((counts().pending, counts().done, counts().overdue), (2, 1, 1));
    expect(inUrgent('Old bill'), findsOneWidget);
    expect(inUrgent('Tax'), findsOneWidget, reason: 'it has a date');
    expect(inUrgent('Passport'), findsNothing);
    await tap(tester, inUrgent('1 more'));
    expect(inUrgent('Passport'), findsOneWidget);
    await tap(tester, inUrgent('Fewer'));
    expect(inUrgent('Passport'), findsNothing);

    // Another day has its own numbers, but what is late stays late.
    await tap(tester, find.byTooltip('The day after'));
    expect((counts().pending, counts().done, counts().overdue), (0, 0, 1));
    await tap(tester, 'Today');
    expect(counts().pending, 2);

    await tap(tester, inUrgent('Tax'));
    expect(written('Mark as done'), findsOneWidget);
    expect(find.text('Tax'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('nothing moves if the phone is set to show no animations',
      (tester) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    await openApp(tester, phone, const AuraApp(), fill: fill);
    expect(find.text('Milk').hitTestable(), findsOneWidget);
    expect(tester.hasRunningAnimations, isFalse);
    await closeApp(tester);
  });

  testWidgets('Settings know what was changed on another page', (tester) async {
    await openApp(tester, phone, const AuraApp());
    bool isOn() => tester
        .widget<SwitchListTile>(
            find.widgetWithText(SwitchListTile, 'Process my words'))
        .value;
    await tap(tester, 'Settings');
    await tester.ensureVisible(find.text('Process my words'));
    expect(isOn(), isFalse);
    await tap(tester, 'Home');
    await CaptureConsent.set(true);
    await tap(tester, 'Settings');
    expect(isOn(), isTrue);

    // A page of the settings covers the bar, and leads back to them.
    await tap(tester, 'AI service');
    expect(find.byType(PillBar).hitTestable(), findsNothing);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.byType(PillBar).hitTestable(), findsOneWidget);
    expect(written('Settings').hitTestable(), findsWidgets);
    await closeApp(tester);
  });
}
