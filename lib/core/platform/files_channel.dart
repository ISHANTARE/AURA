import 'package:flutter/services.dart';

/// Android's own dialogs for files.
abstract final class FilesChannel {
  static const _channel = MethodChannel('aura/files');

  /// Lets the user choose where to keep [text]. False if they went back.
  static Future<bool> saveText(String name, String text) async =>
      await _channel
          .invokeMethod<bool>('saveText', {'name': name, 'text': text}) ??
      false;

  /// Lets the user choose a file and returns its text, or null.
  static Future<String?> openText() =>
      _channel.invokeMethod<String>('openText');

  /// Shows a file of the `shared_media` folder in another app. False if no app
  /// can show it.
  static Future<bool> view(String fileName, String mimeType) async =>
      await _channel.invokeMethod<bool>(
          'view', {'fileName': fileName, 'mimeType': mimeType}) ??
      false;
}
