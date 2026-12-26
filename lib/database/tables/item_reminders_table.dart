import 'package:drift/drift.dart';

import 'items_table.dart';

/// When to remind about an item, in minutes before its time. An item without
/// a row here is silent.
class ItemReminders extends Table {
  TextColumn get itemId =>
      text().references(Items, #id, onDelete: KeyAction.cascade)();
  IntColumn get minutesBefore => integer()();

  @override
  Set<Column> get primaryKey => {itemId, minutesBefore};
}
