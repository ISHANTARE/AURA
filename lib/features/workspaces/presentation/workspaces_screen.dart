import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../database/app_database.dart';
import 'workspace_editor.dart';
import 'workspace_look.dart';

final _openCountsProvider = StreamProvider.autoDispose<Map<String, int>>(
    (ref) => ref
        .watch(databaseProvider)
        .workspaceDao
        .watchOpenCounts(ref.watch(nowProvider)));

final _archivedProvider = StreamProvider.autoDispose<List<Workspace>>(
    (ref) => ref.watch(databaseProvider).workspaceDao.archived().watch());

class WorkspacesScreen extends ConsumerWidget {
  const WorkspacesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final counts = ref.watch(_openCountsProvider).valueOrNull ?? const {};
    final archived = ref.watch(_archivedProvider).valueOrNull ?? const [];

    Future<void> add() async {
      final id = await showWorkspaceEditor(context);
      if (id != null && context.mounted) await context.push('/workspace/$id');
    }

    return Scaffold(
      appBar: AppBar(
        titleSpacing: Gaps.l,
        title: const Text('Workspaces'),
        actions: [
          IconButton(
              tooltip: 'New workspace',
              icon: const Icon(Icons.add),
              onPressed: add),
        ],
      ),
      body: Live(ref.watch(workspacesProvider), builder: (workspaces) {
        if (workspaces.isEmpty && archived.isEmpty) {
          return Notice(
            icon: Icons.folder_outlined,
            title: 'No workspaces',
            text: 'Keep things apart that do not belong together, such as '
                'work, home and a trip.',
            action: OutlinedButton(
                onPressed: add, child: const Text('New workspace')),
          );
        }
        return PageList(
          bottom: Gaps.fab,
          children: [
            const SizedBox(height: Gaps.m),
            if (workspaces.isNotEmpty)
              CardGroup(children: [
                for (final w in workspaces)
                  ListTile(
                    key: ValueKey(w.id),
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: Gaps.l, vertical: Gaps.xs),
                    leading: WorkspaceBadge.of(w),
                    title: Text(w.name),
                    subtitle: Text(switch (counts[w.id] ?? 0) {
                      0 => 'Nothing open',
                      final n => '$n open',
                    }),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => context.push('/workspace/${w.id}'),
                  ),
              ]),
            if (archived.isNotEmpty) ...[
              const SectionTitle('Archived'),
              CardGroup(children: [
                for (final w in archived)
                  ListTile(
                    key: ValueKey(w.id),
                    leading: WorkspaceBadge.of(w),
                    title: Text(w.name),
                    trailing: IconButton(
                      tooltip: 'Bring back ${w.name}',
                      icon: const Icon(Icons.unarchive_outlined),
                      onPressed: () => attempt(
                          context,
                          () => ref
                              .read(workspaceServiceProvider)
                              .setArchived(w.id, archived: false)),
                    ),
                    onTap: () => context.push('/workspace/${w.id}'),
                  ),
              ]),
            ],
          ],
        );
      }),
    );
  }
}
