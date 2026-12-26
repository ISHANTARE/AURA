import 'package:aura/app.dart';
import 'package:aura/database/app_database.dart';
import 'package:aura/features/capture/presentation/capture_sheet.dart';
import 'package:aura/features/home/presentation/home_screen.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/presentation/item_form.dart';
import 'package:aura/features/items/presentation/item_screen.dart';
import 'package:aura/features/items/presentation/new_item_screen.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:aura/features/workspaces/presentation/workspace_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

/// What the user typed or chose is never thrown away without a question.
void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  late String idea;
  Future<void> fill(AppDatabase db) async {
    final items = ItemService(db, onChanged: (_) async {});
    idea = (await items
            .create(const ItemDraft(type: ItemType.note, title: 'Idea')))
        .id;
    await items.create(const ItemDraft(type: ItemType.task, title: 'Pay rent'));
    await WorkspaceService(db, items).create('College');
  }

  Future<AppDatabase> open(WidgetTester tester) =>
      openApp(tester, phone, const AuraApp(), fill: fill);
  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await settle(tester);
  }

  Future<void> tapNotification(WidgetTester tester, String route) async {
    phone.route = route;
    await phone.call('aura/navigation', 'routeWaiting');
    await settle(tester);
  }

  Future<void> say(WidgetTester tester, String words) async {
    await tap(tester, find.byTooltip('Tell AURA'));
    await tap(tester, 'Type instead');
    await tester.enterText(find.byType(TextField).last, words);
    await tester.pump();
    await tap(tester, 'Save');
  }

  group('corrections in "Is this right?"', () {
    Future<void> correct(WidgetTester tester) async {
      await say(tester, 'Buy milk at 6 or 7');
      expect(find.text('Is this right?'), findsOneWidget);
      await tester.enterText(find.byType(TextField).first, 'Oat milk');
      await settle(tester);
    }

    testWidgets('survive a swipe', (tester) async {
      await open(tester);
      await correct(tester);
      final sheet = tester.getRect(find.byType(BottomSheet));
      await tester.flingFrom(
          Offset(sheet.center.dx, sheet.top + 12), const Offset(0, 500), 2000);
      await settle(tester);
      expect(find.text('Oat milk'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('survive a notification', (tester) async {
      await open(tester);
      await correct(tester);
      await tapNotification(tester, '/item/$idea');
      expect(find.text('Discard your changes?'), findsOneWidget);
      await tap(tester, 'Keep editing');
      expect(find.text('Oat milk'), findsOneWidget);
      expect(find.byType(ItemScreen), findsNothing);

      await tapNotification(tester, '/item/$idea');
      await tap(tester, 'Discard');
      expect(find.byType(CaptureSheet), findsNothing);
      expect(find.byType(ItemScreen), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('are asked about once on the way to a tab', (tester) async {
      await open(tester);
      await correct(tester);
      await tapNotification(tester, '/alarms');
      await tap(tester, 'Discard');
      expect(find.text('Discard your changes?'), findsNothing);
      expect(find.byType(CaptureSheet), findsNothing);
      await closeApp(tester);
    });

    testWidgets('survive "Say it differently"', (tester) async {
      await open(tester);
      await correct(tester);
      await tap(tester, 'Say it differently');
      expect(find.text('Discard your changes?'), findsOneWidget);
      await tap(tester, 'Keep editing');
      expect(find.text('Oat milk'), findsOneWidget);
      await closeApp(tester);
    });
  });

  testWidgets('a capture sheet can be closed with its button', (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('Tell AURA'));
    await tap(tester, find.byTooltip('Close'));
    expect(find.byType(CaptureSheet), findsNothing);
    expect(find.byType(HomeScreen), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets(
      'a notification over the question of an alarm leaves the app whole',
      (tester) async {
    phone.alerts.status['exactAlarms'] = false;
    final db = await open(tester);
    await say(tester, 'Wake me up at 7:15 am');
    expect(find.text('Let alarms ring on time?'), findsOneWidget);
    await tapNotification(tester, '/item/$idea');
    expect(tester.takeException(), isNull);
    expect(find.byType(ItemScreen), findsOneWidget);
    await back(tester);
    expect(find.byType(HomeScreen), findsOneWidget);
    expect((await db.itemDao.getAllActive()).map((i) => i.type),
        contains(ItemType.alarm));
    await closeApp(tester);
  });

  testWidgets('a new alarm is saved once, even if a notification comes between',
      (tester) async {
    phone.alerts.status['exactAlarms'] = false;
    final db = await open(tester);
    await tap(tester, 'Alarms');
    await tap(tester, find.byTooltip('New alarm'));
    await tap(tester, 'Tap to choose the time');
    await tap(tester, 'OK');
    await tap(tester, 'Save');
    expect(find.text('Let alarms ring on time?'), findsOneWidget);
    await tapNotification(tester, '/item/$idea');
    await back(tester);
    expect(find.byType(NewItemScreen), findsNothing);
    expect(
        (await db.itemDao.getAllActive())
            .where((i) => i.type == ItemType.alarm),
        hasLength(1));
    await closeApp(tester);
  });

  group('Back closes an open menu, not the page:', () {
    testWidgets('item', (tester) async {
      await open(tester);
      await tap(tester, 'Pay rent');
      await tap(tester, find.byTooltip('More'));
      expect(find.text('Duplicate'), findsOneWidget);
      await back(tester);
      expect(find.text('Duplicate'), findsNothing);
      expect(find.byType(ItemScreen), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('new item', (tester) async {
      await open(tester);
      await tap(tester, find.byTooltip('New task'));
      await tester.enterText(find.byType(TextField).first, 'Draft');
      await tap(tester, 'Priority');
      expect(find.text('High'), findsOneWidget);
      await back(tester);
      expect(find.text('High'), findsNothing);
      expect(find.textContaining('Discard'), findsNothing);
      await tap(tester, 'Priority');
      await tap(tester, 'High');
      expect(find.text('High'), findsOneWidget);
      await closeApp(tester);
    });

    testWidgets('workspace', (tester) async {
      await open(tester);
      await tap(tester, 'Workspaces');
      await tap(tester, 'College');
      for (final (menu, entry) in [('Add', 'New event'), ('More', 'Edit')]) {
        await tap(tester, find.byTooltip(menu));
        expect(find.text(entry), findsOneWidget);
        await back(tester);
        expect(find.text(entry), findsNothing);
        expect(find.byType(WorkspaceScreen), findsOneWidget);
      }
      await closeApp(tester);
    });
  });

  testWidgets('a look at "Note" does not cost the date', (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('New task'));
    await tester.enterText(find.byType(TextField).first, 'Pay rent');
    await tap(tester, 'Time');
    await tap(tester, 'OK');
    await tap(tester, 'Repeat');
    await tap(tester, 'Every day');
    List<(String, String?)> rows() => [
          for (final row in tester.widgetList<FormRow>(find.byType(FormRow)))
            (row.label, row.value),
        ];
    final before = rows();
    await tap(tester, 'Note');
    await tester.enterText(find.byType(TextField).first, 'Pay the rent');
    await tap(tester, 'Task');
    expect(rows(), before);
    expect(find.text('Pay the rent'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('the question names what would be lost', (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('New task'));
    await tester.enterText(find.byType(TextField).first, 'Buy milk');
    await tester.pump();
    await tapNotification(tester, '/item/$idea');
    await tapNotification(tester, '/');
    expect(find.text('Discard “Buy milk”?'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a choice counts as much as words', (tester) async {
    await open(tester);
    await tap(tester, find.byTooltip('New task'));
    await tap(tester, 'Priority');
    await tap(tester, 'High');
    await back(tester);
    expect(find.text('Discard this task?'), findsOneWidget);
    await tap(tester, 'Discard');
    await tap(tester, find.byTooltip('New task'));
    await tap(tester, 'Workspace');
    await tap(tester, 'College');
    await back(tester);
    expect(find.text('Discard this task?'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('says how many more there are to delete', (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      final items = ItemService(db, onChanged: (_) async {});
      for (var i = 0; i < 11; i++) {
        await items.create(
            ItemDraft(type: ItemType.task, title: 'Call number $i back'));
      }
    });
    await say(tester, 'Delete call');
    expect(find.text('Which one should go?'), findsOneWidget);
    expect(find.textContaining('3 more'), findsOneWidget);
    await closeApp(tester);
  });

  testWidgets('a workspace that is being named is kept', (tester) async {
    await open(tester);
    await tap(tester, 'Workspaces');
    await tap(tester, find.byTooltip('New workspace'));
    await tester.enterText(find.byType(TextField).first, 'Summer trip');
    await settle(tester);
    await tester.tapAt(const Offset(200, 20));
    await settle(tester);
    expect(find.text('Summer trip'), findsOneWidget);
    await tap(tester, 'Keep editing');
    await tap(tester, 'Create workspace');
    expect(find.text('Summer trip'), findsWidgets);
    await closeApp(tester);
  });

  testWidgets('a step found by searching opens its task', (tester) async {
    await openApp(tester, phone, const AuraApp(), fill: (db) async {
      final items = ItemService(db, onChanged: (_) async {});
      final trip = await items
          .create(const ItemDraft(type: ItemType.task, title: 'Trip'));
      await items.create(ItemDraft(
          type: ItemType.task, title: 'Get the visa', parentId: trip.id));
    });
    await tap(tester, find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'visa');
    await settle(tester);
    expect(find.textContaining('Step'), findsOneWidget);
    await tap(tester, 'Get the visa');
    expect(find.text('Trip'), findsOneWidget);
    expect(find.text('Get the visa'), findsOneWidget);
    await closeApp(tester);
  });
}
