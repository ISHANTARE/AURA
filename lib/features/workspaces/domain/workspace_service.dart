import 'package:drift/drift.dart';
import 'package:uuid/uuid.dart';

import '../../../database/app_database.dart';
import '../../items/domain/item_service.dart';

/// The only place that changes workspaces.
class WorkspaceService {
  WorkspaceService(this._db, this._items);

  final AppDatabase _db;
  final ItemService _items;

  static const String defaultColor = '#7B6FF0';
  static const String defaultIcon = 'folder';

  /// Creates a workspace. If one has that name already, returns that one.
  Future<Workspace> create(
    String name, {
    String colorHex = defaultColor,
    String iconKey = defaultIcon,
  }) async {
    final trimmed = name.trim();
    final all = await _all();
    final existing = await named(name);
    if (existing != null) {
      if (existing.isArchived) await setArchived(existing.id, archived: false);
      return (await _db.workspaceDao.getById(existing.id))!;
    }
    final id = const Uuid().v4();
    final nowMs = DateTime.now().millisecondsSinceEpoch;
    await _db.workspaceDao.insertWorkspace(WorkspacesCompanion.insert(
      id: id,
      name: trimmed,
      colorHex: Value(colorHex),
      iconKey: Value(iconKey),
      sortOrder: Value(
          all.fold(0, (max, w) => w.sortOrder >= max ? w.sortOrder + 1 : max)),
      createdAt: nowMs,
      updatedAt: nowMs,
    ));
    return (await _db.workspaceDao.getById(id))!;
  }

  Future<List<Workspace>> _all() async => [
        ...await _db.workspaceDao.getAll(),
        ...await _db.workspaceDao.archived().get(),
      ];

  /// The workspace with exactly this name, archived or not.
  Future<Workspace?> named(String name) async => (await _all())
      .where((w) => w.name.toLowerCase() == name.trim().toLowerCase())
      .firstOrNull;

  /// The workspace that [name] means, by whole words: "my college workspace"
  /// is "College", but "IT" is not part of "fitness".
  Future<Workspace?> find(String name) async {
    List<String> words(String text) => [
          for (final m
              in RegExp(r'[\p{L}\p{N}]+', unicode: true).allMatches(text))
            m[0]!.toLowerCase(),
        ];
    final wanted = words(name)
        .where((w) => !const {'my', 'the', 'workspace', 'space'}.contains(w))
        .toSet();
    if (wanted.isEmpty) return null;
    final all = await _db.workspaceDao.getAll();
    return all
            .where((w) =>
                words(w.name).toSet().difference(wanted).isEmpty &&
                wanted.length == words(w.name).toSet().length)
            .firstOrNull ??
        all.where((w) => words(w.name).toSet().containsAll(wanted)).firstOrNull;
  }

  Future<void> edit(String id,
          {String? name, String? colorHex, String? iconKey}) =>
      _db.workspaceDao.updateFields(
        id,
        WorkspacesCompanion(
          name: name == null ? const Value.absent() : Value(name.trim()),
          colorHex: Value.absentIfNull(colorHex),
          iconKey: Value.absentIfNull(iconKey),
        ),
      );

  Future<void> setArchived(String id, {required bool archived}) =>
      _db.workspaceDao
          .updateFields(id, WorkspacesCompanion(isArchived: Value(archived)));

  /// Deletes a workspace, and its items too if [withItems]. Otherwise they
  /// stay, without a workspace.
  Future<Undo> delete(String id, {required bool withItems}) async {
    final ids = [
      for (final item in await _db.itemDao.inWorkspace(id).get()) item.id,
    ];
    final undoItems = ids.isEmpty
        ? null
        : withItems
            ? await _items.deleteAll(ids)
            : await _items.moveAllToWorkspace(ids, null);
    await _db.workspaceDao.updateFields(
        id,
        WorkspacesCompanion(
            deletedAt: Value(DateTime.now().millisecondsSinceEpoch)));
    return () async {
      await _db.workspaceDao
          .updateFields(id, const WorkspacesCompanion(deletedAt: Value(null)));
      await undoItems?.call();
    };
  }
}
