import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/navigation/leave_guard.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../database/app_database.dart';
import '../../items/domain/item_time.dart';
import '../../items/presentation/item_look.dart';
import '../../items/presentation/item_tile.dart';
import '../../notes/presentation/notes_screen.dart';
import 'workspace_editor.dart';
import 'workspace_look.dart';

final _workspaceProvider = StreamProvider.autoDispose
    .family<Workspace?, String>(
        (ref, id) => ref.watch(databaseProvider).workspaceDao.watchById(id));

final _itemsProvider = StreamProvider.autoDispose.family<List<Item>, String>(
    (ref, id) => ref.watch(databaseProvider).itemDao.inWorkspace(id).watch());

class WorkspaceScreen extends ConsumerStatefulWidget {
  const WorkspaceScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<WorkspaceScreen> createState() => _WorkspaceScreenState();
}

class _WorkspaceScreenState extends ConsumerState<WorkspaceScreen> {
  Workspace? _last;

  String get id => widget.id;

  Future<void> _delete(Workspace w, int count) async {
    var withItems = false;
    if (count > 0) {
      final choice = await showDialog<bool>(
        context: context,
        builder: (context) => AlertDialog(
          title: Text('Delete “${w.name}”?'),
          content: Text(count == 1
              ? 'There is one item in it.'
              : 'There are $count items in it.'),
          actionsOverflowDirection: VerticalDirection.up,
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel')),
            TextButton(
                style: TextButton.styleFrom(
                    foregroundColor: Theme.of(context).colorScheme.error),
                onPressed: () => Navigator.pop(context, true),
                child: Text(count == 1 ? 'Delete the item too' : 'Delete all')),
            FilledButton(
                onPressed: () => Navigator.pop(context, false),
                child: Text(count == 1 ? 'Keep the item' : 'Keep the items')),
          ],
        ),
      );
      if (choice == null || !mounted) return;
      withItems = choice;
    }
    final service = ref.read(workspaceServiceProvider);
    final change = changeWithUndo(context, 'Deleted: ${w.name}',
        () => service.delete(w.id, withItems: withItems));
    closePage(context);
    await change;
  }

  @override
  Widget build(BuildContext context) {
    final workspace = ref.watch(_workspaceProvider(id));
    if (workspace.valueOrNull case final value?) _last = value;
    // Deleting it closes this page. While it slides away, it stays as it was.
    final isInFront = ModalRoute.of(context)?.isCurrent ?? true;
    final w = isInFront ? workspace.valueOrNull : _last;
    if (w == null) {
      return Scaffold(
        appBar: AppBar(),
        body: workspace.hasValue
            ? const Notice(
                icon: Icons.search_off,
                title: 'This workspace no longer exists')
            : Live(workspace, builder: (_) => const SizedBox.shrink()),
      );
    }
    final items = ref.watch(_itemsProvider(id));
    final count = items.valueOrNull?.where((i) => !i.isSubtask).length ?? 0;
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Row(
          children: [
            WorkspaceBadge.of(w, size: 32),
            const SizedBox(width: Gaps.m),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(w.name, overflow: TextOverflow.ellipsis),
                  if (w.isArchived)
                    Text('Archived',
                        style: Theme.of(context).textTheme.bodySmall),
                ],
              ),
            ),
          ],
        ),
        actions: [
          MenuAnchor(
            builder: (context, menu, _) => IconButton(
              tooltip: 'Add',
              icon: const Icon(Icons.add),
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            ),
            menuChildren: [
              for (final type in [ItemType.task, ItemType.event, ItemType.note])
                MenuItemButton(
                  leadingIcon: Icon(type.icon),
                  onPressed: () =>
                      context.push('/new?type=${type.name}&workspace=$id'),
                  child: Text('New ${type.label.toLowerCase()}'),
                ),
            ],
          ),
          MenuAnchor(
            builder: (context, menu, _) => IconButton(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert),
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            ),
            menuChildren: [
              MenuItemButton(
                leadingIcon: const Icon(Icons.edit_outlined),
                onPressed: () => showWorkspaceEditor(context, workspace: w),
                child: const Text('Edit'),
              ),
              MenuItemButton(
                leadingIcon: Icon(w.isArchived
                    ? Icons.unarchive_outlined
                    : Icons.archive_outlined),
                onPressed: () {
                  final service = ref.read(workspaceServiceProvider);
                  final wasArchived = w.isArchived;
                  changeWithUndo(
                      context,
                      wasArchived
                          ? '${w.name} is back'
                          : '${w.name} is in the archive', () async {
                    await service.setArchived(id, archived: !wasArchived);
                    return () => service.setArchived(id, archived: wasArchived);
                  });
                },
                child: Text(w.isArchived ? 'Bring back' : 'Archive'),
              ),
              MenuItemButton(
                leadingIcon: const Icon(Icons.delete_outline),
                onPressed: () => _delete(w, count),
                child: const Text('Delete'),
              ),
            ],
          ),
        ],
      ),
      body: Live(items, builder: (items) {
        final now = ref.watch(nowProvider);
        final parts = [
          for (final i in items)
            if (!i.isSubtask) i
        ];
        final open = [
          for (final i in parts)
            if (i.isOpen && i.type != ItemType.note) i,
        ]..sort((a, b) {
            final first = a.timeAt(now), second = b.timeAt(now);
            if (first == null || second == null) {
              return first == second ? 0 : (first == null ? 1 : -1);
            }
            return first.compareTo(second);
          });
        final notes = parts.where((i) => i.type == ItemType.note).toList();
        final done = [
          for (final i in parts)
            if (i.isDone && i.type != ItemType.note) i,
        ];
        if (parts.isEmpty) {
          return Notice(
            icon: w.icon,
            title: 'Nothing in here yet',
            text: 'Add something with +, or name the workspace when you speak.',
          );
        }
        return PageList(children: [
          if (open.isNotEmpty) ...[
            const SectionTitle('Open'),
            CardGroup(children: [
              for (final i in open)
                ItemTile(i,
                    key: ValueKey(i.id),
                    showWorkspace: false,
                    isLate: i.isOverdueAt(now)),
            ]),
          ],
          if (notes.isNotEmpty) ...[
            const SectionTitle('Notes'),
            for (final n in notes)
              Padding(
                padding: const EdgeInsets.only(bottom: Gaps.s),
                child: NoteCard(n, key: ValueKey(n.id)),
              ),
          ],
          if (done.isNotEmpty) ...[
            const SectionTitle('Done'),
            CardGroup(children: [
              for (final i in done)
                ItemTile(i, key: ValueKey(i.id), showWorkspace: false),
            ]),
          ],
        ]);
      }),
    );
  }
}
