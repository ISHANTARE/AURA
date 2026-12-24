import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

/// Keeps the app's downloaded fonts "still loading" for the whole test, so
/// that text uses the placeholder font and no test depends on the network.
void holdBackDownloadedFonts() {
  GoogleFonts.config.allowRuntimeFetching = false;
  TestWidgetsFlutterBinding.instance.defaultBinaryMessenger
      .setMockMessageHandler(
          'flutter/assets', (_) => Completer<ByteData?>().future);
}
