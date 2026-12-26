import 'package:drift/drift.dart';

import '../app_database.dart';

part 'item_dao.g.dart';

/// Reads items. To change one, use `ItemService`, which also keeps its
/// reminders right.
@DriftAccessor(tables: [Items, ItemReminders, Attachments, DailyLogs])
class ItemDao extends DatabaseAccessor<AppDatabase> with _$ItemDaoMixin {
  ItemDao(super.db);

  Future<Item?> getById(String id) =>
      (select(items)..where((t) => t.id.equals(id))).getSingleOrNull();

  Stream<Item?> watchById(String id) =>
      (select(items)..where((t) => t.id.equals(id) & t.deletedAt.isNull()))
          .watchSingleOrNull();

  SimpleSelectStatement<$ItemsTable, Item> _active() => select(items)
    ..where((t) => t.deletedAt.isNull())
    ..orderBy([(t) => OrderingTerm.desc(t.updatedAt)]);

  Stream<List<Item>> watchAllActive() => _active().watch();

  Future<List<Item>> getAllActive() => _active().get();

  Selectable<Item> inWorkspace(String workspaceId) =>
      (_active()..where((t) => t.workspaceId.equals(workspaceId)));

  Selectable<Item> subtasks(String parentId) => (select(items)
    ..where((t) => t.parentId.equals(parentId) & t.deletedAt.isNull())
    ..orderBy([(t) => OrderingTerm.asc(t.createdAt)]));

  static const int searchLimit = 100;

  /// Items whose title, notes or original words contain [query], best match
  /// first. Only a task shows its steps, so those of anything else are left
  /// out.
  Future<List<Item>> search(String query) {
    final escaped = query
        .replaceAll(r'\', r'\\')
        .replaceAll('%', r'\%')
        .replaceAll('_', r'\_');
    Expression<bool> has(Expression<String> column, [String before = '%']) =>
        column.like('$before$escaped%', escapeChar: r'\');
    final parents = alias(items, 'parents');
    final tasks = selectOnly(parents)
      ..addColumns([parents.id])
      ..where(parents.deletedAt.isNull() &
          parents.category.isIn(const ['alarm', 'note']).not() &
          parents.kind.isIn(const ['alarm', 'note', 'event']).not());
    return (select(items)
          ..where((t) =>
              t.deletedAt.isNull() &
              (t.parentId.isNull() | t.parentId.isInQuery(tasks)) &
              (has(t.title) | has(t.notes) | has(t.aiTranscript)))
          ..orderBy([
            (t) => OrderingTerm.desc(has(t.title, '')),
            (t) => OrderingTerm.desc(has(t.title)),
            (t) => OrderingTerm.desc(t.status.equals('pending')),
            (t) => OrderingTerm.desc(t.updatedAt),
          ])
          ..limit(searchLimit))
        .get();
  }

  /// Minutes before its time at which the item reminds, nearest first.
  Selectable<int> reminderMinutes(String itemId) => (select(itemReminders)
        ..where((r) => r.itemId.equals(itemId))
        ..orderBy([(r) => OrderingTerm.asc(r.minutesBefore)]))
      .map((r) => r.minutesBefore);

  Future<Map<String, List<int>>> getAllReminders() async {
    final byItem = <String, List<int>>{};
    for (final row in await select(itemReminders).get()) {
      (byItem[row.itemId] ??= []).add(row.minutesBefore);
    }
    return byItem;
  }

  Selectable<Attachment> attachmentsOf(String itemId) => (select(attachments)
    ..where((a) => a.itemId.equals(itemId))
    ..orderBy([(a) => OrderingTerm.asc(a.createdAt)]));

  /// Repeating items that were completed on the day [logDate] (yyyymmdd).
  Stream<Set<String>> watchCompletedOn(int logDate) => (select(dailyLogs)
        ..where(
            (l) => l.logDate.equals(logDate) & l.status.equals('completed')))
      .map((l) => l.itemId)
      .watch()
      .map((ids) => ids.toSet());

  /// How often a repeating item has been completed.
  Stream<int> watchCompletionCount(String itemId) {
    final count = dailyLogs.id.count();
    return (selectOnly(dailyLogs)
          ..addColumns([count])
          ..where(dailyLogs.itemId.equals(itemId) &
              dailyLogs.status.equals('completed')))
        .map((row) => row.read(count) ?? 0)
        .watchSingle();
  }
}
