import 'package:aura/app.dart';
import 'package:aura/core/navigation/app_shell.dart';
import 'package:aura/core/navigation/pill_bar.dart';
import 'package:aura/database/app_database.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

/// Notifications, the tile and the floating button can ask for a screen while
/// anything at all is open.
void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  Future<void> tapNotification(WidgetTester tester, String route) async {
    phone.route = route;
    await phone.call('aura/navigation', 'routeWaiting');
    await settle(tester);
  }

  /// Which of the five main pages is in front.
  int tab(WidgetTester tester) => tester
      .widget<PillBar>(find.byType(PillBar, skipOffstage: false))
      .selected;
  bool isOnTabs(WidgetTester tester) =>
      find.byType(AppShell).hitTestable().evaluate().isNotEmpty;

  testWidgets('from any tab to any other', (tester) async {
    await openApp(tester, phone, const AuraApp());
    for (final label in ['Notes', 'Workspaces', 'Settings', 'Home']) {
      await tap(tester, label);
      await tapNotification(tester, '/alarms');
      expect(tab(tester), 1, reason: 'from $label');
    }
    await closeApp(tester);
  });

  testWidgets('an open sheet does not stay on top', (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      await ItemService(db, onChanged: (_) async {})
          .create(const ItemDraft(type: ItemType.note, title: 'Idea'));
    });
    await tap(tester, 'Notes');
    await tester.longPress(find.text('Idea'));
    await settle(tester);
    expect(find.text('Duplicate'), findsOneWidget);
    await tapNotification(tester, '/alarms');
    expect(find.text('Duplicate'), findsNothing);
    expect(tab(tester), 1);
    await closeApp(tester);
  });

  testWidgets('an item opens on the page, not on an open sheet',
      (tester) async {
    late Item idea;
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      idea = await ItemService(db, onChanged: (_) async {})
          .create(const ItemDraft(type: ItemType.note, title: 'Idea'));
    });
    await tap(tester, 'Notes');
    await tester.longPress(find.text('Idea'));
    await settle(tester);
    await tapNotification(tester, '/item/${idea.id}');
    expect(find.byTooltip('More'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Duplicate'), findsNothing);
    expect(isOnTabs(tester), isTrue);
    await closeApp(tester);
  });

  testWidgets('AI settings that are not saved are not thrown away',
      (tester) async {
    await openApp(tester, phone, const AuraApp());
    await tap(tester, find.byTooltip('Settings'));
    await tap(tester, 'AI service');
    await tester.enterText(find.byType(TextField).last, 'test-key');
    await tester.pump();
    await tapNotification(tester, '/alarms');
    expect(find.text('Discard your changes?'), findsOneWidget);
    await tap(tester, 'Keep editing');
    expect(written('Save and test'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('typed text is safe while a calendar is open', (tester) async {
    await openApp(tester, phone, const AuraApp());
    await tap(tester, find.byTooltip('New task'));
    await tester.enterText(find.byType(TextField).first, 'Half a thought');
    await tap(tester, 'Date');
    expect(find.byType(DatePickerDialog), findsOneWidget);

    await tapNotification(tester, '/alarms');
    expect(find.text('Discard “Half a thought”?'), findsOneWidget);
    await tap(tester, 'Keep editing');
    expect(find.text('Half a thought'), findsOneWidget);

    await tapNotification(tester, '/alarms');
    await tap(tester, 'Discard');
    await settle(tester);
    expect(isOnTabs(tester), isTrue);
    expect(tab(tester), 1, reason: 'the screen that was asked for');
    await closeApp(tester);
  });

  testWidgets('a question that is open is answered first', (tester) async {
    await openApp(tester, phone, const AuraApp());
    await tap(tester, find.byTooltip('New task'));
    await tester.enterText(find.byType(TextField).first, 'Half a thought');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('Discard “Half a thought”?'), findsOneWidget);

    await tapNotification(tester, '/alarms');
    expect(find.text('Discard “Half a thought”?'), findsOneWidget);
    await tap(tester, 'Discard');
    expect(isOnTabs(tester), isTrue);
    expect(tab(tester), 1, reason: 'the screen that was asked for');
    await closeApp(tester);
  });

  testWidgets('the morning summary shows today', (tester) async {
    await openApp(tester, phone, const AuraApp());
    await tap(tester, find.byTooltip('The day after'));
    expect(find.textContaining('Today · '), findsNothing);
    await tapNotification(tester, '/');
    expect(find.textContaining('Today · '), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('saving and going back at once leaves only one page',
      (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      await WorkspaceService(db, ItemService(db, onChanged: (_) async {}))
          .create('Trip');
    });
    await tap(tester, 'Workspaces');
    await tap(tester, 'Trip');
    await tap(tester, find.byTooltip('Add'));
    await tap(tester, 'New task');
    await tester.enterText(find.byType(TextField).first, 'Tickets');
    await tester.tap(written('Save'));
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(written('New task'), findsNothing);
    expect(find.text('Tickets').hitTestable(), findsOneWidget,
        reason: 'the workspace is still open');
    await closeApp(tester);
  });
}
