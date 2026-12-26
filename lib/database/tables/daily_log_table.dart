import 'package:drift/drift.dart';

import 'items_table.dart';

/// Which days of a repeating item were completed.
class DailyLogs extends Table {
  /// `<item id>_<yyyymmdd>`, so a day cannot be counted twice.
  TextColumn get id => text()();
  TextColumn get itemId =>
      text().references(Items, #id, onDelete: KeyAction.cascade)();

  /// The day as the number yyyymmdd.
  IntColumn get logDate => integer()();

  /// 'completed'. Older versions also wrote 'missed'.
  TextColumn get status => text()();
  IntColumn get doneAt => integer().nullable()();
  IntColumn get createdAt => integer()();

  @override
  Set<Column> get primaryKey => {id};
}
