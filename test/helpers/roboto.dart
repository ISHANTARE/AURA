import 'dart:io';

import 'package:flutter/services.dart';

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
