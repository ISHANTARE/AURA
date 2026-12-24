import 'dart:io';

import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'daos/item_dao.dart';
import 'daos/offline_queue_dao.dart';
import 'daos/workspace_dao.dart';
import 'migrations/to_v6.dart';
import 'migrations/to_v7.dart';
import 'tables/attachments_table.dart';
import 'tables/daily_log_table.dart';
import 'tables/item_reminders_table.dart';
import 'tables/items_table.dart';
import 'tables/offline_queue_table.dart';
import 'tables/workspaces_table.dart';

export 'daos/item_dao.dart';
export 'daos/offline_queue_dao.dart';
export 'daos/workspace_dao.dart';
export 'tables/attachments_table.dart';
export 'tables/daily_log_table.dart';
export 'tables/item_reminders_table.dart';
export 'tables/items_table.dart';
export 'tables/offline_queue_table.dart';
export 'tables/workspaces_table.dart';

part 'app_database.g.dart';

/// AURA's only database, the source of truth for everything the user saved.
///
/// The app, the capture sheet, the share sheet and background work each open
/// their own connection to it.
@DriftDatabase(
  tables: [
    Workspaces,
    Items,
    ItemReminders,
    Attachments,
    DailyLogs,
    OfflineQueues,
  ],
  daos: [ItemDao, WorkspaceDao, OfflineQueueDao],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 7;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        // Two connections can get here together, or the app can be killed
        // half-way, so creating and upgrading must be safe to repeat.
        onCreate: (m) => transaction(() async {
          for (final index in allSchemaEntities.whereType<Index>()) {
            await customStatement('DROP INDEX IF EXISTS ${index.entityName}');
          }
          await m.createAll();
        }),
        onUpgrade: (m, from, to) async {
          if (from < 6) {
            // Rebuilding a table is only possible with this off, and it cannot
            // be changed inside a transaction.
            await customStatement('PRAGMA foreign_keys = OFF');
            await transaction(() => migrateToV6(this, m, from));
          }
          await transaction(() => migrateToV7(this, m));
        },
        beforeOpen: (details) async {
          await customStatement('PRAGMA busy_timeout = 10000');
          await customStatement('PRAGMA foreign_keys = ON');
        },
      );

  /// Re-runs every live query. The capture sheet, the share sheet and
  /// background work write through their own connections, which live queries
  /// here cannot notice.
  void refreshFromDisk() => markTablesUpdated(allTables);

  /// Deletes everything the user saved.
  Future<void> wipeAllData() async {
    await transaction(() async {
      // In this order, no row points to one that is already gone.
      await delete(attachments).go();
      await delete(itemReminders).go();
      await delete(dailyLogs).go();
      await delete(items).go();
      await delete(workspaces).go();
      await delete(offlineQueues).go();
    });
    // Without this, the deleted text would stay readable in the file.
    await customStatement('VACUUM');
  }
}

QueryExecutor _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    return NativeDatabase.createInBackground(
      File(p.join(dir.path, 'aura.db')),
      setup: (db) {
        // First, so that everything after it waits for other connections
        // instead of failing.
        db.execute('PRAGMA busy_timeout = 10000');
        // Switching needs an exclusive lock, so only do it once.
        final mode = db.select('PRAGMA journal_mode').first.values.first;
        if (mode.toString().toLowerCase() != 'wal') {
          db.execute('PRAGMA journal_mode = WAL');
        }
        db.execute('PRAGMA synchronous = NORMAL');
        db.execute('PRAGMA foreign_keys = ON');
      },
    );
  });
}
