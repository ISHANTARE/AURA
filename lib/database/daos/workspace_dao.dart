import 'package:drift/drift.dart';

import '../app_database.dart';

part 'workspace_dao.g.dart';

@DriftAccessor(tables: [Workspaces, Items])
class WorkspaceDao extends DatabaseAccessor<AppDatabase>
    with _$WorkspaceDaoMixin {
  WorkspaceDao(super.db);

  SimpleSelectStatement<$WorkspacesTable, Workspace> _select(bool archived) =>
      select(workspaces)
        ..where((w) => w.isArchived.equals(archived) & w.deletedAt.isNull())
        ..orderBy([
          (w) => OrderingTerm.asc(w.sortOrder),
          (w) => OrderingTerm.asc(w.createdAt),
        ]);

  Stream<List<Workspace>> watchAll() => _select(false).watch();

  Future<List<Workspace>> getAll() => _select(false).get();

  Selectable<Workspace> archived() => _select(true);

  Stream<List<Workspace>> watchWithArchived() =>
      (select(workspaces)..where((w) => w.deletedAt.isNull())).watch();

  Future<Workspace?> getById(String id) =>
      (select(workspaces)..where((w) => w.id.equals(id))).getSingleOrNull();

  Stream<Workspace?> watchById(String id) =>
      (select(workspaces)..where((w) => w.id.equals(id) & w.deletedAt.isNull()))
          .watchSingleOrNull();

  /// How many items the page of each workspace lists as open: no notes, no
  /// subtasks, and no events that are over at [now].
  Stream<Map<String, int>> watchOpenCounts(DateTime now) {
    final count = items.id.count();
    final today = DateTime(now.year, now.month, now.day);
    return (selectOnly(items)
          ..addColumns([items.workspaceId, count])
          ..where(items.deletedAt.isNull() &
              items.workspaceId.isNotNull() &
              items.parentId.isNull() &
              items.status.equals('pending') &
              items.kind.isNotValue('note') &
              items.category.isNotValue('note') &
              (items.kind.isNotValue('event') |
                  items.startTime.isNull() |
                  items.isRecurring |
                  items.endTime
                      .isBiggerOrEqualValue(now.millisecondsSinceEpoch) |
                  items.endTime.isNull() &
                      items.startTime
                          .isBiggerOrEqualValue(today.millisecondsSinceEpoch)))
          ..groupBy([items.workspaceId]))
        .watch()
        .map((rows) => {
              for (final row in rows)
                row.read(items.workspaceId)!: row.read(count) ?? 0,
            });
  }

  /// Everything a deleted workspace would take with it.
  Future<int> countItems(String id) async {
    final count = items.id.count();
    final row = await (selectOnly(items)
          ..addColumns([count])
          ..where(items.workspaceId.equals(id) &
              items.deletedAt.isNull() &
              items.parentId.isNull()))
        .getSingle();
    return row.read(count) ?? 0;
  }

  Future<void> insertWorkspace(WorkspacesCompanion workspace) =>
      into(workspaces).insert(workspace);

  Future<void> updateFields(String id, WorkspacesCompanion changes) =>
      (update(workspaces)..where((w) => w.id.equals(id))).write(changes
          .copyWith(updatedAt: Value(DateTime.now().millisecondsSinceEpoch)));
}
