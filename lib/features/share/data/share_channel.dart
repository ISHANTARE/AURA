import 'package:flutter/services.dart';

import '../../items/data/attachment_store.dart';

/// What another app handed over.
class SharedContent {
  const SharedContent({
    this.text = '',
    this.subject = '',
    this.files = const [],
    this.skipped = 0,
  });

  factory SharedContent.fromMap(Map<Object?, Object?> map) => SharedContent(
        text: map['text'] as String? ?? '',
        subject: map['subject'] as String? ?? '',
        files: [
          for (final file in map['files'] as List? ?? const [])
            SharedFile(
              path: (file as Map)['path'] as String,
              name: file['name'] as String,
              mimeType: file['mimeType'] as String,
            ),
        ],
        skipped: map['skipped'] as int? ?? 0,
      );

  final String text;
  final String subject;
  final List<SharedFile> files;

  /// Files that were too large, too many or could not be read.
  final int skipped;

  bool get isEmpty => text.isEmpty && subject.isEmpty && files.isEmpty;
}

/// The connection to `ShareActivity.kt`.
class ShareChannel {
  const ShareChannel();

  static const MethodChannel _channel = MethodChannel('aura/share');

  /// Waits until all files are copied.
  Future<SharedContent> content() async => SharedContent.fromMap(
      await _channel.invokeMethod<Map<Object?, Object?>>('content') ??
          const {});

  Future<void> close() => _channel.invokeMethod('close');
}
