import 'package:aura/app.dart';
import 'package:aura/core/navigation/pill_bar.dart';
import 'package:aura/features/items/domain/item_draft.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/items/domain/item_time.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/fonts.dart';
import '../helpers/run_app.dart';

/// Flutter reports a button that does not fit, but not a word that is broken
/// into two lines or cut off.
void main() {
  setUpAll(loadFonts);

  RenderParagraph paragraph(WidgetTester tester, String text) =>
      tester.renderObject(
          find.descendant(of: written(text), matching: find.byType(RichText)));

  int linesOf(WidgetTester tester, String text) => paragraph(tester, text)
      .getBoxesForSelection(
          TextSelection(baseOffset: 0, extentOffset: text.length))
      .map((box) => box.top.round())
      .toSet()
      .length;

  for (final scale in [1.0, 1.3, 2.0]) {
    testWidgets('words are whole on a small phone, text x$scale',
        (tester) async {
      await openApp(tester, FakePhone(), const AuraApp(),
          size: const Size(320, 640), textScale: scale, fill: (db) async {
        final service =
            WorkspaceService(db, ItemService(db, onChanged: (_) async {}));
        final old = await service.create('Electronics');
        await service.setArchived(old.id, archived: true);
      });
      for (final word in ['Pending', 'Done', 'Overdue', 'Urgent']) {
        final name = paragraph(tester, word);
        expect(name.size.width,
            greaterThanOrEqualTo(name.getMaxIntrinsicWidth(double.infinity)),
            reason: word);
      }
      await tap(tester, 'Workspaces');
      final tab = tester.renderObject<RenderParagraph>(find.descendant(
          of: find.descendant(
              of: find.byType(PillBar), matching: find.text('Workspaces')),
          matching: find.byType(RichText)));
      expect(tab.size.height, lessThan(24), reason: 'one line');
      // Twice as large, a long word is wider than the whole row.
      if (scale < 2) expect(linesOf(tester, 'Electronics'), 1);
      await tap(tester, find.byTooltip('Bring back Electronics'));
      expect(written('Archived'), findsNothing);
      await closeApp(tester);
    });
  }

  for (final size in const [Size(360, 740), Size(740, 360)]) {
    testWidgets('a long message is not cut with large text, $size',
        (tester) async {
      final today = DateTime.now();
      await openApp(tester, FakePhone(), const AuraApp(),
          size: size, textScale: size.width > 500 ? 1.3 : 2, fill: (db) async {
        await ItemService(db, onChanged: (_) async {}).create(ItemDraft(
            type: ItemType.task,
            title: 'Call the dentist about the invoice of November',
            time: DateTime(today.year, today.month, today.day - 1)));
      });
      await tap(tester, 'Move to today');
      final message = find.textContaining('Moved to today');
      final text = tester.renderObject<RenderParagraph>(
          find.descendant(of: message, matching: find.byType(RichText)));
      expect(text.didExceedMaxLines, isFalse);
      expect(tester.getTopLeft(find.byType(SnackBar)).dy, greaterThan(0));
      await closeApp(tester);
    });
  }
}
