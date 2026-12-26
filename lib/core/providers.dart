import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../database/app_database.dart';
import '../features/items/domain/item_service.dart';
import '../features/reminders/domain/alert_sync.dart';
import '../features/workspaces/domain/workspace_service.dart';
import 'settings/app_settings.dart';

final databaseProvider = Provider<AppDatabase>((ref) {
  final db = AppDatabase();
  ref.onDispose(db.close);
  return db;
});

final alertSyncProvider =
    Provider<AlertSync>((ref) => AlertSync(ref.watch(databaseProvider)));

final itemServiceProvider = Provider<ItemService>((ref) => ItemService(
      ref.watch(databaseProvider),
      onChanged: ref.watch(alertSyncProvider).run,
      standardReminder: () => ref.read(settingsProvider).defaultReminder,
    ));

final workspaceServiceProvider = Provider<WorkspaceService>((ref) =>
    WorkspaceService(
        ref.watch(databaseProvider), ref.watch(itemServiceProvider)));

/// Every item that is not deleted.
final itemsProvider = StreamProvider<List<Item>>(
    (ref) => ref.watch(databaseProvider).itemDao.watchAllActive());

final workspacesProvider = StreamProvider<List<Workspace>>(
    (ref) => ref.watch(databaseProvider).workspaceDao.watchAll());

final _allWorkspacesProvider = StreamProvider<List<Workspace>>(
    (ref) => ref.watch(databaseProvider).workspaceDao.watchWithArchived());

/// The workspace of an item, archived or not.
final workspaceByIdProvider = Provider.family<Workspace?, String?>((ref, id) =>
    ref
        .watch(_allWorkspacesProvider)
        .valueOrNull
        ?.where((w) => w.id == id)
        .firstOrNull);
