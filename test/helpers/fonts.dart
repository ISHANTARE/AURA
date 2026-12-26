import 'dart:io';

import 'package:flutter/services.dart';

/// Loads the fonts of the app. The one that tests use by default draws every
/// letter as a square, so no word would be as wide as on a phone.
Future<void> loadFonts() async {
  final files = Directory('assets/fonts').listSync().whereType<File>();
  for (final family in ['Inter', 'Lucide']) {
    final loader = FontLoader(family);
    for (final file in files) {
      if (file.path.endsWith('.ttf') && file.path.contains(family)) {
        loader.addFont(
            Future.value(ByteData.sublistView(file.readAsBytesSync())));
      }
    }
    await loader.load();
  }
}
