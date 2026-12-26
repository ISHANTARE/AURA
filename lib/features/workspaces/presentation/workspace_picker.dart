import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/layout.dart';
import 'workspace_editor.dart';
import 'workspace_look.dart';

/// Null as [id] means "no workspace".
typedef WorkspaceChoice = ({String? id});

Future<WorkspaceChoice?> showWorkspacePicker(
  BuildContext context,
  String? current,
) =>
    showSheet<WorkspaceChoice>(
      context,
      builder: (_) => _WorkspacePicker(current: current),
    );

class _WorkspacePicker extends ConsumerWidget {
  const _WorkspacePicker({required this.current});

  final String? current;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final workspaces = ref.watch(workspacesProvider).valueOrNull ?? const [];
    void choose(String? id) =>
        Navigator.pop<WorkspaceChoice>(context, (id: id));
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Gaps.l, 0, Gaps.l, Gaps.s),
          child:
              Text('Workspace', style: Theme.of(context).textTheme.titleLarge),
        ),
        Flexible(
          child: ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.only(bottom: Gaps.l),
            children: [
              ListTile(
                leading: const SizedBox.square(
                    dimension: 40, child: Icon(AppIcons.blocked)),
                title: const Text('No workspace'),
                selected: current == null,
                trailing: current == null ? const Icon(AppIcons.check) : null,
                onTap: () => choose(null),
              ),
              for (final w in workspaces)
                ListTile(
                  leading: WorkspaceBadge.of(w),
                  title: Text(w.name),
                  selected: w.id == current,
                  trailing: w.id == current ? const Icon(AppIcons.check) : null,
                  onTap: () => choose(w.id),
                ),
              ListTile(
                leading: const SizedBox.square(
                    dimension: 40, child: Icon(AppIcons.add)),
                title: const Text('New workspace'),
                onTap: () async {
                  final id = await showWorkspaceEditor(context);
                  if (id != null && context.mounted) choose(id);
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
