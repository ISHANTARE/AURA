import 'dart:io';
import 'package:flutter/foundation.dart';
import 'package:drift/drift.dart';
import 'package:drift/native.dart';
import 'package:path_provider/path_provider.dart';
import 'package:path/path.dart' as p;

import 'tables/workspaces_table.dart';
import 'tables/workspace_sections_table.dart';
import 'tables/items_table.dart';
import 'tables/reminders_schedule_table.dart';
import 'tables/notes_table.dart';
import 'tables/shared_content_table.dart';
import 'tables/notification_log_table.dart';
import 'tables/ai_actions_log_table.dart';
import 'tables/offline_queue_table.dart';
import 'tables/daily_log_table.dart';
import 'tables/sync_queue_table.dart';

import 'daos/item_dao.dart';
import 'daos/workspace_dao.dart';
import 'daos/notification_dao.dart';
import 'daos/offline_queue_dao.dart';
import 'daos/daily_log_dao.dart';
import 'daos/shared_content_dao.dart';

export 'tables/workspaces_table.dart';
export 'tables/workspace_sections_table.dart';
export 'tables/items_table.dart';
export 'tables/reminders_schedule_table.dart';
export 'tables/notes_table.dart';
export 'tables/shared_content_table.dart';
export 'tables/notification_log_table.dart';
export 'tables/ai_actions_log_table.dart';
export 'tables/offline_queue_table.dart';
export 'tables/daily_log_table.dart';
export 'tables/sync_queue_table.dart';

export 'daos/item_dao.dart';
export 'daos/workspace_dao.dart';
export 'daos/notification_dao.dart';
export 'daos/offline_queue_dao.dart';
export 'daos/daily_log_dao.dart';
export 'daos/shared_content_dao.dart';

part 'app_database.g.dart';

bool _isAlreadyExistsError(Object error) {
  final msg = error.toString().toLowerCase();
  return msg.contains('already exists') || msg.contains('duplicate column');
}

/// AURA v2 Single SQLite Database
///
/// Clean Architecture Rule: All database writes MUST go through DAOs or Use Cases.
/// Never access database instance directly inside widgets.
@DriftDatabase(
  tables: [
    Workspaces,
    WorkspaceSections,
    Items,
    RemindersSchedule,
    Notes,
    SharedContents,
    NotificationLogs,
    AiActionsLogs,
    OfflineQueues,
    DailyLogs,
    SyncQueues,
  ],
  daos: [
    ItemDao,
    WorkspaceDao,
    NotificationDao,
    OfflineQueueDao,
    DailyLogDao,
    SharedContentDao,
  ],
)
class AppDatabase extends _$AppDatabase {
  AppDatabase() : super(_openConnection());
  AppDatabase.forTesting(super.executor);

  @override
  int get schemaVersion => 5;

  @override
  MigrationStrategy get migration => MigrationStrategy(
        onCreate: (m) async {
          await m.createAll();
        },
        onUpgrade: (m, from, to) async {
          if (from < 2) {
            // Idempotently create any tables missing from schema v1.
            // Only 'already exists' errors are ignored; genuine I/O errors rethrow.
            for (final table in allTables) {
              try {
                await m.createTable(table);
              } catch (e) {
                if (_isAlreadyExistsError(e)) {
                  debugPrint('Migration v$fromâ†’v2: '
                      'createTable(${table.actualTableName}) skipped (already exists).');
                } else {
                  rethrow;
                }
              }
            }
          }
          if (from < 3) {
            // Add parentId column for subtask support
            try {
              await m.addColumn(items, items.parentId);
            } catch (e) {
              if (_isAlreadyExistsError(e)) {
                debugPrint('Migration v$fromâ†’v3: addColumn(parent_id) skipped (already exists).');
              } else {
                rethrow;
              }
            }
          }
          if (from < 4) {
            // Add soundUri column for per-alarm ringtone persistence
            try {
              await m.addColumn(items, items.soundUri);
            } catch (e) {
              if (_isAlreadyExistsError(e)) {
                debugPrint('Migration v$fromâ†’v4: addColumn(sound_uri) skipped (already exists).');
              } else {
                rethrow;
              }
            }
          }
          if (from < 5) {
            // Add secondary indexes for Items table query performance
            final indexStatements = [
              'CREATE INDEX IF NOT EXISTS items_workspace_id_idx ON items (workspace_id, deleted_at);',
              'CREATE INDEX IF NOT EXISTS items_category_idx ON items (category, deleted_at);',
              'CREATE INDEX IF NOT EXISTS items_kind_idx ON items (kind, deleted_at);',
              'CREATE INDEX IF NOT EXISTS items_status_priority_idx ON items (status, priority, deleted_at);',
              'CREATE INDEX IF NOT EXISTS items_fire_at_idx ON items (fire_at);',
              'CREATE INDEX IF NOT EXISTS items_deadline_idx ON items (deadline);',
              'CREATE INDEX IF NOT EXISTS items_parent_id_idx ON items (parent_id);',
            ];
            for (final sql in indexStatements) {
              try {
                await customStatement(sql);
              } catch (e) {
                if (_isAlreadyExistsError(e)) {
                  debugPrint('Migration v$fromâ†’v5: index already exists.');
                } else {
                  rethrow;
                }
              }
            }
          }
        },
        beforeOpen: (details) async {
          if (details.versionBefore != null && details.versionBefore! > schemaVersion) {
            debugPrint('Database version is newer than supported app schema');
          }
          await customStatement('PRAGMA busy_timeout = 10000;');
          await customStatement('PRAGMA foreign_keys = ON;');
          await customStatement('PRAGMA cache_size = 2000;');
        },
      );

  /// Re-runs every live query. Notification buttons, the capture sheet and the
  /// share sheet write through their own connections, which live queries here
  /// cannot notice.
  void refreshFromDisk() => markTablesUpdated(allTables);

  /// Safely wipes all data from all tables using typed delete queries
  /// so Drift stream observers are immediately notified of empty tables.
  Future<void> wipeAllData() async {
    await customStatement('PRAGMA foreign_keys = OFF;');
    try {
      await transaction(() async {
        for (final table in allTables.toList().reversed) {
          await delete(table).go();
        }
      });
    } finally {
      await customStatement('PRAGMA foreign_keys = ON;');
    }
    try {
      await customStatement('VACUUM;').timeout(const Duration(seconds: 3));
    } catch (e) {
      debugPrint('wipeAllData: VACUUM skipped or timed out: $e');
    }
  }
}

/// Opens the SQLite database file in the application document directory.
LazyDatabase _openConnection() {
  return LazyDatabase(() async {
    final dir = await getApplicationDocumentsDirectory();
    final file = File(p.join(dir.path, 'aura.db'));
    return NativeDatabase.createInBackground(
      file,
      setup: (rawDb) {
        // ALWAYS set busy_timeout FIRST so any lock contention waits up to 10s instead of instantly failing
        rawDb.execute('PRAGMA busy_timeout = 10000;');
        try {
          final result = rawDb.select('PRAGMA journal_mode;');
          final mode = result.isNotEmpty && result.first.isNotEmpty
              ? result.first.values.first?.toString().toLowerCase()
              : null;
          // Only switch to WAL mode if not already active; prevents acquiring exclusive lock unnecessarily
          if (mode != 'wal') {
            rawDb.execute('PRAGMA journal_mode = WAL;');
          }
        } catch (e) {
          debugPrint('setup: PRAGMA journal_mode check error: $e');
        }
        rawDb.execute('PRAGMA synchronous = NORMAL;');
        rawDb.execute('PRAGMA foreign_keys = ON;');
      },
    );
  });
}
