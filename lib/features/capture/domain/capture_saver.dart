import '../../../database/app_database.dart';
import '../../items/domain/item_draft.dart';
import '../../items/domain/item_service.dart';
import '../../items/domain/item_time.dart';
import '../../workspaces/domain/workspace_service.dart';
import 'capture_action.dart';

/// What a capture changed, and how to take it back.
class Saved {
  const Saved({
    required this.undo,
    this.item,
    this.reminders = const {},
    this.workspaceId,
    this.message,
  });

  /// Null if nothing has changed.
  final Undo? undo;

  /// The item that was created, if one was.
  final Item? item;

  /// How many minutes before its time it reminds.
  final Set<int> reminders;
  final String? workspaceId;

  /// What happened, if no item was created.
  final String? message;

  Saved withUndo(Undo undo) => Saved(
      undo: undo,
      item: item,
      reminders: reminders,
      workspaceId: workspaceId,
      message: message);
}

/// Carries out what a capture asked for.
class CaptureSaver {
  CaptureSaver(this._db, this._items, this._workspaces);

  final AppDatabase _db;
  final ItemService _items;
  final WorkspaceService _workspaces;

  /// Saves without asking if nothing was guessed. Returns null if the user has
  /// to look first, which is always so for deletions and new workspaces.
  ///
  /// With the [id] of a waiting capture, it is saved only once, even if the
  /// app was closed before the capture could be removed from the list.
  Future<Saved?> saveIfClear(Understanding understood, {String? id}) async {
    final action = understood.action;
    if (!understood.isSure || action is! CreateItem) return null;
    final name = action.workspaceName;
    final workspace = name == null ? null : await _workspaces.find(name);
    if (name != null && workspace == null) return null;
    final existing = id == null ? null : await _db.itemDao.getById(id);
    if (existing != null) return _saved(existing);
    return saveItem(action.draft.copyWith(workspaceId: workspace?.id), id: id);
  }

  Future<Saved> saveItem(ItemDraft draft, {String? id}) async =>
      _saved(await _items.create(draft, id: id));

  Future<Saved> _saved(Item item) async => Saved(
        item: item,
        reminders: (await _db.itemDao.reminderMinutes(item.id).get()).toSet(),
        undo: () => _items.undoCreate(item.id),
      );

  /// Saves what the user has checked, in a [newWorkspace] if they want one.
  Future<Saved> saveReviewed(
    ItemDraft draft, {
    String? newWorkspace,
    String? id,
  }) async {
    if (newWorkspace == null) return saveItem(draft, id: id);
    final workspace = await createWorkspace(newWorkspace);
    final saved = await saveItem(
        draft.copyWith(workspaceId: workspace.workspaceId),
        id: id);
    return saved.withUndo(() async {
      await saved.undo?.call();
      await workspace.undo?.call();
    });
  }

  Future<Saved> createWorkspace(String name) async {
    final existing = await _workspaces.named(name);
    final workspace = await _workspaces.create(name);
    final (id, title) = (workspace.id, workspace.name);
    if (existing == null) {
      return Saved(
        workspaceId: id,
        message: 'Workspace “$title” created',
        undo: () => _workspaces.delete(id, withItems: false),
      );
    }
    return existing.isArchived
        ? Saved(
            workspaceId: id,
            message: 'Workspace “$title” is back from the archive',
            undo: () => _workspaces.setArchived(id, archived: true),
          )
        : Saved(
            workspaceId: id,
            message: 'You already have a workspace “$title”',
            undo: null,
          );
  }

  Future<Saved> deleteItem(Item item) async => Saved(
        undo: await _items.delete(item.id),
        message: 'Deleted: ${item.title}',
      );

  Future<Saved> deleteWorkspace(
    Workspace workspace, {
    required bool withItems,
  }) async =>
      Saved(
        undo: await _workspaces.delete(workspace.id, withItems: withItems),
        message: 'Deleted: ${workspace.name}',
      );

  Future<Workspace?> findWorkspace(String name) => _workspaces.find(name);

  /// Items that [name] may mean, closest first. Only titles count: a task
  /// must not be offered because its notes mention the word.
  Future<List<Item>> findItems(String name) async {
    Set<String> words(String text) => {
          for (final m
              in RegExp(r'[\p{L}\p{N}]+', unicode: true).allMatches(text))
            m[0]!.toLowerCase(),
        };
    const filler = {'the', 'my', 'a', 'an', 'to', 'task', 'reminder', 'note'};
    var wanted = words(name).difference(filler);
    if (wanted.isEmpty) wanted = words(name);
    if (wanted.isEmpty) return const [];
    final matches = [
      for (final item in await _db.itemDao.getAllActive())
        if (!item.isSubtask && words(item.title).containsAll(wanted)) item,
    ];
    int distance(Item item) =>
        words(item.title).length * 2 + (item.isOpen ? 0 : 1);
    return matches..sort((a, b) => distance(a).compareTo(distance(b)));
  }
}
