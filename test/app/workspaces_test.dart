import 'package:aura/app.dart';
import 'package:aura/core/theme/app_icons.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/items/domain/recurrence.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

void main() {
  late FakePhone phone;
  setUp(() => phone = FakePhone());

  final today = DateTime.now();
  DateTime inDays(int days) =>
      DateTime(today.year, today.month, today.day + days, 10);

  testWidgets('events that are over are not open any more', (tester) async {
    await openApp(tester, phone, const AuraApp(), size: const Size(411, 1300),
        fill: (db) async {
      final items = ItemService(db, onChanged: (_) async {});
      final college = await WorkspaceService(db, items).create('College');
      Future<void> add(ItemType type, String title, int days,
              [Recurrence? rule]) =>
          items.create(ItemDraft(
              type: type,
              title: title,
              time: inDays(days),
              recurrence: rule,
              workspaceId: college.id));
      await add(ItemType.event, 'Lecture 1', -30);
      await add(ItemType.event, 'Lecture 2', -7);
      await add(ItemType.event, 'Lecture 3', 7);
      await add(ItemType.event, 'Lab', 1, Recurrence.daily);
      await add(ItemType.task, 'Essay', -2);
      // Without an end nobody knows when it is over, so the day decides.
      await items.create(ItemDraft(
          type: ItemType.event,
          title: 'Meeting',
          time: DateTime(today.year, today.month, today.day),
          workspaceId: college.id));
      await add(ItemType.alarm, 'Get up', 2);
    });
    await tap(tester, 'Workspaces');
    expect(find.text('5 open'), findsOneWidget);
    await tap(tester, 'College');
    double y(String text) => tester.getTopLeft(written(text)).dy;
    for (final open in ['Lecture 3', 'Lab', 'Essay', 'Meeting', 'Get up']) {
      expect(y(open), inExclusiveRange(y('Open'), y('Past')), reason: open);
    }
    expect(y('Lecture 2'), greaterThan(y('Past')));
    expect(y('Lecture 1'), greaterThan(y('Lecture 2')), reason: 'newest first');
    await closeApp(tester);
  });

  testWidgets('a name that exists is explained where the user looks',
      (tester) async {
    await openApp(tester, phone, const AuraApp(), size: const Size(320, 568),
        fill: (db) async {
      await WorkspaceService(db, ItemService(db, onChanged: (_) async {}))
          .create('College');
    });
    await tap(tester, 'Workspaces');
    await tap(tester, find.byIcon(AppIcons.add).last);
    tester.view.viewInsets = const FakeViewPadding(bottom: 250 * 3);
    await tester.enterText(find.byType(TextField), 'college');
    await settle(tester);
    await tap(tester, 'Create workspace');
    final problem = find.textContaining('already have a workspace');
    expect(problem.hitTestable(), findsOneWidget);
    expect(tester.getRect(problem).bottom, lessThan(568 - 250));
    await closeApp(tester);
  });
}
