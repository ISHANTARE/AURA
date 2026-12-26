import 'package:aura/app.dart';
import 'package:aura/core/theme/app_icons.dart';
import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  Future<void> fill(AppDatabase db) async {
    final items = ItemService(db, onChanged: (_) async {});
    final trip = await WorkspaceService(db, items).create(
        'A workspace with quite a long name that does not fit into one line');
    final today = DateTime.now();
    DateTime at(int day, int hour) =>
        DateTime(today.year, today.month, today.day + day, hour);
    const long = 'A task whose name is so long that it needs more than one '
        'line on every phone that exists, however wide it is';
    await items.create(ItemDraft(
        type: ItemType.task,
        title: long,
        time: at(-2, 9),
        priority: ItemPriority.high,
        workspaceId: trip.id,
        notes: long));
    await items.create(ItemDraft(
        type: ItemType.task,
        title: 'Water plants',
        time: endOfDay(today),
        allDay: true,
        recurrence: Recurrence.daily));
    await items.create(ItemDraft(
        type: ItemType.event,
        title: 'Dentist',
        time: at(1, 10),
        end: at(1, 11),
        place: 'High Street 5'));
    await items.create(ItemDraft(
        type: ItemType.alarm,
        title: 'Wake up',
        time: at(1, 7),
        recurrence: Recurrence.weekly(const [1, 2, 3, 4, 5])));
    await items.create(const ItemDraft(
        type: ItemType.note, title: 'Parking', notes: 'The code is 4821'));
    await items.create(const ItemDraft(type: ItemType.task, title: 'Undated'));
    await db.offlineQueueDao
        .add(id: 'q', text: 'Something said offline', spokenAt: today);
  }

  // A tooltip is not enough: Android reads the label.
  void expectNames(WidgetTester tester) {
    final nameless = <String>[];
    bool look(SemanticsNode node) {
      final data = node.getSemanticsData();
      if (data.hasAction(SemanticsAction.tap) &&
          '${data.label}${data.value}${data.hint}'.trim().isEmpty) {
        nameless.add('${data.tooltip} ${data.rect}');
      }
      if (!node.mergeAllDescendantsIntoThisNode) node.visitChildren(look);
      return true;
    }

    look(tester.getSemantics(find.byType(MaterialApp)));
    expect(nameless, isEmpty, reason: 'a screen reader has no name for these');
  }

  // Every screen, on a small phone with large text and on a tablet, in both
  // themes. Flutter reports any text or button that does not fit.
  for (final (name, size, scale, mode) in const [
    ('small phone, large text', Size(320, 568), 2.0, 'dark'),
    ('phone', Size(411, 890), 1.0, 'light'),
    ('phone on its side', Size(890, 411), 1.3, 'dark'),
    ('tablet', Size(1280, 800), 1.0, 'light'),
  ]) {
    testWidgets('everything fits and has a name: $name', (tester) async {
      // Say where it is while the page is still there.
      final report = FlutterError.onError;
      FlutterError.onError = (details) {
        debugPrint(
            'PROBLEM ${details.toString().split('\n').where((l) => l.contains('overflowed') || l.contains('.dart:') || l.contains('creator')).join('\n')}');
        report?.call(details);
      };
      addTearDown(() => FlutterError.onError = report);
      await openApp(tester, phone, const AuraApp(),
          size: size,
          textScale: scale,
          fill: fill,
          prefs: {
            'onboarding_complete': true,
            'USER_NAME': 'Maximiliana',
            'THEME_MODE': mode,
          });
      Future<void> scroll() async {
        final middle = tester.getCenter(find.byType(MaterialApp));
        for (var i = 0; i < 8; i++) {
          await tester.dragFrom(middle, const Offset(0, -250));
          await tester.pump(const Duration(milliseconds: 50));
        }
        await settle(tester);
      }

      Future<void> back() async {
        expectNames(tester);
        await tester.binding.handlePopRoute();
        await settle(tester);
      }

      expectNames(tester);
      await scroll();
      await tap(tester, 'Undated');
      await scroll();
      await back();
      for (final tab in ['Alarms', 'Workspaces', 'Notes']) {
        await tap(tester, tab);
        await scroll();
        expectNames(tester);
        await tap(tester, find.byIcon(AppIcons.add).last);
        await scroll();
        await back();
      }
      await tap(tester, 'Parking');
      await scroll();
      await back();
      await tap(tester, 'Workspaces');
      await tap(tester, find.textContaining('A workspace with'));
      await scroll();
      await back();
      await tap(tester, 'Home');
      await tap(tester, find.byTooltip('Search'));
      await tester.enterText(find.byType(TextField), 'a');
      await settle(tester);
      await scroll();
      await back();
      await tap(tester, find.byTooltip('Settings'));
      await tap(tester, 'AI service');
      await scroll();
      await back();
      await tap(tester, 'Privacy policy');
      await scroll();
      await back();
      await scroll();
      await back();
      await tap(tester, find.byTooltip('Tell AURA'));
      await tap(tester, 'Type instead');
      await back();
      await closeApp(tester);
    });

    testWidgets('the first start and the sheets fit: $name', (tester) async {
      phone.alerts.status = {
        for (final key in phone.alerts.status.keys) key: false,
      };
      await openApp(tester, phone, const AuraApp(),
          size: size, textScale: scale, prefs: {'THEME_MODE': mode});
      Future<void> scroll() async {
        await tester.dragFrom(
            tester.getCenter(find.byType(MaterialApp)), const Offset(0, -2000));
        await settle(tester);
      }

      for (var page = 0; page < 2; page++) {
        await scroll();
        await tap(tester, find.byType(FilledButton));
      }
      await scroll();
      await tap(tester, 'Not now');
      expect(find.byTooltip('Tell AURA'), findsOneWidget);

      // Every kind of item with everything filled in.
      await tap(tester, AppIcons.add);
      for (final type in ['Event', 'Alarm']) {
        await tap(tester, type);
        if (type == 'Alarm') await tap(tester, 'OK');
        await tester.enterText(
            find.byType(TextField).first, 'A name that is rather long');
        await tap(tester, type == 'Alarm' ? 'Tap to change' : 'Date');
        await tap(tester, 'OK');
        await tap(tester, 'Repeat');
        await scroll();
        await tap(tester, 'Weekdays');
      }
      await closeApp(tester);
    });
  }
}
