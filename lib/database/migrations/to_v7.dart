import 'package:drift/drift.dart';

import '../app_database.dart';
import 'to_v6.dart';

/// Version 7 remembers which occurrence of an item was snoozed.
Future<void> migrateToV7(AppDatabase db, Migrator m) async {
  // The upgrade to 6 creates the current table, and another connection may
  // have finished first.
  if ((await columnsOf(db, 'items')).contains('snoozed_due')) return;
  await m.addColumn(db.items, db.items.snoozedDue);
}
