import 'package:drift/drift.dart';

import 'items_table.dart';

/// Files shared into AURA and kept with an item.
@TableIndex(name: 'attachments_item_id_idx', columns: {#itemId})
class Attachments extends Table {
  TextColumn get id => text()();
  TextColumn get itemId =>
      text().references(Items, #id, onDelete: KeyAction.cascade)();

  /// Name of the file inside the app's `shared_media` folder.
  TextColumn get fileName => text()();

  /// The name the user knows.
  TextColumn get displayName => text()();
  TextColumn get mimeType => text()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}
