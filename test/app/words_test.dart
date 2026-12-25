import 'dart:io';

import 'package:aura/app.dart';
import 'package:aura/features/items/domain/item_service.dart';
import 'package:aura/features/workspaces/domain/workspace_service.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import '../helpers/fake_phone.dart';
import '../helpers/run_app.dart';

/// Loads the font of Android. The one that tests use by default draws every
/// letter as a square, so no word would be as wide as on a phone.
Future<void> loadRoboto() async {
  final fonts = Directory('${Platform.environment['FLUTTER_ROOT']}'
      '/bin/cache/artifacts/material_fonts');
  final loader = FontLoader('Roboto');
  for (final file in fonts.listSync().whereType<File>()) {
    // The case of the names is not the same in every version of Flutter.
    if (RegExp(r'roboto-(regular|medium|bold)\.ttf$', caseSensitive: false)
        .hasMatch(file.path)) {
      loader
          .addFont(Future.value(ByteData.sublistView(file.readAsBytesSync())));
    }
  }
  await loader.load();
}

/// Flutter reports a button that does not fit, but not a word that is broken
/// into two lines or cut off.
void main() {
  setUpAll(loadRoboto);

  RenderParagraph paragraph(WidgetTester tester, String text) =>
      tester.renderObject(find.descendant(
          of: find.text(text), matching: find.byType(RichText)));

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
      for (final day in ['Mon', 'Wed', 'Sun']) {
        final name = paragraph(tester, day);
        expect(name.size.width,
            greaterThanOrEqualTo(name.getMaxIntrinsicWidth(double.infinity)),
            reason: day);
      }
      final (mon, tue) = (find.text('Mon'), find.text('Tue'));
      expect(tester.getTopLeft(tue).dx - tester.getTopRight(mon).dx,
          greaterThan(3));
      expect(linesOf(tester, 'Workspaces'), 1);
      await tap(tester, 'Workspaces');
      // Twice as large, a long word is wider than the whole row.
      if (scale < 2) expect(linesOf(tester, 'Electronics'), 1);
      await tap(tester, find.byTooltip('Bring back Electronics'));
      expect(find.text('Archived'), findsNothing);
      await closeApp(tester);
    });
  }
}
