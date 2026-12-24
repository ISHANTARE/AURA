import '../../../database/app_database.dart';
import '../../items/domain/item_draft.dart';
import '../../items/domain/item_service.dart';
import '../../items/domain/item_time.dart';
import '../../workspaces/domain/workspace_service.dart';
import 'capture_action.dart';

/// What a capture changed, and how to take it back.
class Saved {
  const Saved({required this.undo, this.item, this.workspaceId, this.message});

  final Undo undo;

  /// The item that was created, if one was.
  final Item? item;
  final String? workspaceId;

  /// What happened, if no item was created.
  final String? message;

  Saved withUndo(Undo undo) =>
      Saved(undo: undo, item: item, workspaceId: workspaceId, message: message);
}

/// Carries out what a capture asked for.
class CaptureSaver {
  CaptureSaver(this._db, this._items, this._workspaces);

  final AppDatabase _db;
  final ItemService _items;
  final WorkspaceService _workspaces;

  /// Saves without asking if nothing was guessed. Returns null if the user has
  /// to look first, which is always so for deletions and new workspaces.
  Future<Saved?> saveIfClear(Understanding understood) async {
    final action = understood.action;
    if (!understood.isSure || action is! CreateItem) return null;
    final name = action.workspaceName;
    final workspace = name == null ? null : await _workspaces.find(name);
    if (name != null && workspace == null) return null;
    return saveItem(action.draft.copyWith(workspaceId: workspace?.id));
  }

  Future<Saved> saveItem(ItemDraft draft) async {
    final item = await _items.create(draft);
    return Saved(item: item, undo: () => _items.undoCreate(item.id));
  }

  /// Saves what the user has checked, in a [newWorkspace] if they want one.
  Future<Saved> saveReviewed(ItemDraft draft, {String? newWorkspace}) async {
    if (newWorkspace == null) return saveItem(draft);
    final workspace = await createWorkspace(newWorkspace);
    final saved =
        await saveItem(draft.copyWith(workspaceId: workspace.workspaceId));
    return saved.withUndo(() async {
      await saved.undo();
      await workspace.undo();
    });
  }

  Future<Saved> createWorkspace(String name) async {
    final existing = await _workspaces.named(name);
    final workspace = await _workspaces.create(name);
    return Saved(
      workspaceId: workspace.id,
      message: existing == null
          ? 'Workspace “${workspace.name}” created'
          : 'You already have a workspace “${workspace.name}”',
      undo: () async {
        if (existing == null) {
          await _workspaces.delete(workspace.id, withItems: false);
        }
      },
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
