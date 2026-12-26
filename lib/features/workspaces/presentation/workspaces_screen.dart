import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_icons.dart';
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

    return Scaffold(
      appBar: AppBar(
        titleSpacing: Gaps.l,
        title: const Caps('Workspaces'),
      ),
      body: Live(ref.watch(workspacesProvider), builder: (workspaces) {
        if (workspaces.isEmpty && archived.isEmpty) {
          return Notice(
            icon: AppIcons.folder,
            title: 'No workspaces',
            text: 'Keep things apart that do not belong together, such as '
                'work, home and a trip.',
            action: OutlinedButton(
                onPressed: () => addWorkspace(context),
                child: const Text('New workspace')),
          );
        }
        return PageList(
          bottom: Gaps.fab,
          children: [
            const SizedBox(height: Gaps.m),
            if (workspaces.isNotEmpty)
              _Grid(children: [
                for (final w in workspaces)
                  _WorkspaceCard(w,
                      key: ValueKey(w.id), openCount: counts[w.id] ?? 0),
              ]),
            if (archived.isNotEmpty) ...[
              SectionTitle('Archived',
                  icon: AppIcons.archive, count: archived.length),
              CardGroup(children: [
                for (final w in archived)
                  ListTile(
                    key: ValueKey(w.id),
                    leading: WorkspaceBadge.of(w),
                    title: Text(w.name),
                    trailing: IconAction(
                      'Bring back ${w.name}',
                      AppIcons.unarchive,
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

/// Cards side by side, as many as fit.
class _Grid extends StatelessWidget {
  const _Grid({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
        builder: (context, box) {
          final least = 140 * MediaQuery.textScalerOf(context).scale(1);
          final columns = (box.maxWidth / least).floor().clamp(1, 3);
          return Column(
            spacing: Gaps.m,
            children: [
              for (var i = 0; i < children.length; i += columns)
                IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: Gaps.m,
                    children: [
                      for (var j = i; j < i + columns; j++)
                        Expanded(
                            child: j < children.length
                                ? children[j]
                                : const SizedBox.shrink()),
                    ],
                  ),
                ),
            ],
          );
        },
      );
}

class _WorkspaceCard extends StatelessWidget {
  const _WorkspaceCard(this.workspace, {super.key, required this.openCount});

  final Workspace workspace;
  final int openCount;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    return Card(
      child: InkWell(
        onTap: () => context.push('/workspace/${workspace.id}'),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ColoredBox(
                color: workspace.color, child: const SizedBox(height: 6)),
            Padding(
              padding: const EdgeInsets.all(Gaps.m),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  WorkspaceBadge.of(workspace, size: 36),
                  const SizedBox(height: Gaps.m),
                  Text(workspace.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: text.titleSmall),
                  const SizedBox(height: 2),
                  Text(openCount == 0 ? 'Nothing open' : '$openCount open',
                      style: text.labelSmall),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
