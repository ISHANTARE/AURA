import 'dart:io';

import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../../database/app_database.dart';

/// A file that another app shared, already copied into AURA's cache.
class SharedFile {
  const SharedFile({
    required this.path,
    required this.name,
    required this.mimeType,
  });

  final String path;
  final String name;
  final String mimeType;
}

/// Files that belong to items, in the app's private `shared_media` folder.
class AttachmentStore {
  AttachmentStore(this._db, {Future<Directory> Function()? folder})
      : _folder = folder ?? _sharedMedia;

  final AppDatabase _db;
  final Future<Directory> Function() _folder;

  static Future<Directory> _sharedMedia() async => Directory(
      p.join((await getApplicationDocumentsDirectory()).path, 'shared_media'));

  /// Copies [file] into the folder and connects it with the item. The original
  /// stays in the cache, so that a failed save can be tried again.
  Future<void> add(String itemId, SharedFile file) async {
    final folder = await (await _folder()).create(recursive: true);
    final id = const Uuid().v4();
    final fileName = '$id${p.extension(file.name).toLowerCase()}';
    // The row first: a file without a row is taken for a leftover.
    await _db.into(_db.attachments).insert(AttachmentsCompanion.insert(
          id: id,
          itemId: itemId,
          fileName: fileName,
          displayName: file.name,
          mimeType: file.mimeType,
          createdAt: DateTime.now().millisecondsSinceEpoch,
        ));
    try {
      await File(file.path).copy(p.join(folder.path, fileName));
    } catch (_) {
      await (_db.delete(_db.attachments)..where((a) => a.id.equals(id))).go();
      rethrow;
    }
  }

  /// Deletes files whose item is gone for good.
  Future<void> removeLeftovers() async {
    final folder = await _folder();
    if (!await folder.exists()) return;
    final files = await folder.list().where((f) => f is File).toList();
    final known = {
      for (final a in await _db.select(_db.attachments).get()) a.fileName,
    };
    for (final file in files) {
      if (!known.contains(p.basename(file.path))) await file.delete();
    }
  }

  Future<void> deleteAll() async {
    final folder = await _folder();
    if (await folder.exists()) await folder.delete(recursive: true);
  }
}
