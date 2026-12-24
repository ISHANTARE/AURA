import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

/// Reads the text in a picture. This happens on the phone.
class ImageText {
  const ImageText();

  Future<String> read(String path) async {
    final recognizer = TextRecognizer();
    try {
      final result =
          await recognizer.processImage(InputImage.fromFilePath(path));
      return result.text.trim();
    } catch (e) {
      // A picture without readable text is still worth keeping.
      debugPrint('No text read: $e');
      return '';
    } finally {
      await recognizer.close();
    }
  }
}
