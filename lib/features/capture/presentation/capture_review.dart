import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../database/app_database.dart';
import '../../items/domain/item_draft.dart';
import '../../items/domain/item_time.dart';
import '../../items/presentation/item_form.dart';
import '../../items/presentation/item_look.dart';
import '../../workspaces/presentation/workspace_look.dart';
import '../../../core/time/clock.dart';
import '../domain/capture_action.dart';
import 'capture_controller.dart';

/// Shows what AURA understood, so that the user can correct or confirm it.
class CaptureReviewView extends ConsumerWidget {
  const CaptureReviewView(this.review, {super.key});

  final CaptureReview review;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notice = review.understood.notice;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (notice != null) ...[
          Text(notice, style: theme.textTheme.bodySmall),
          const SizedBox(height: Gaps.m),
        ],
        switch (review.understood.action) {
          CreateItem(:final draft, :final workspaceName) =>
            _ReviewItem(review, draft, workspaceName: workspaceName),
          CreateWorkspace(:final name) => _ReviewWorkspace(name),
          DeleteByName(
            kind: DeleteKind.item,
            :final name,
            :final otherwise,
          ) =>
            _ReviewDeleteItem(name, canBeNew: otherwise != null),
          DeleteByName(:final name) => _ReviewDeleteWorkspace(name),
          NotAnAction() => _CannotDo(review.text),
        },
        const SizedBox(height: Gaps.s),
        TextButton(
          onPressed: () async {
            final capture = ref.read(captureProvider.notifier);
            if (!ref.read(isCorrectedProvider) ||
                await mayLoseCorrections(context)) {
              capture.edit(review.text);
            }
          },
          child: const Text('Say it differently'),
        ),
      ],
    );
  }
}

/// Asks before corrections are thrown away.
Future<bool> mayLoseCorrections(BuildContext context) => confirm(context,
    title: 'Discard your changes?',
    text: 'Only the words you said are kept.',
    action: 'Discard',
    cancel: 'Keep editing');

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: Gaps.l),
        child: Semantics(
          header: true,
          liveRegion: true,
          child: Text(text, style: Theme.of(context).textTheme.titleLarge),
        ),
      );
}

class _ReviewItem extends ConsumerStatefulWidget {
  const _ReviewItem(this.review, this.draft, {this.workspaceName});

  final CaptureReview review;
  final ItemDraft draft;
  final String? workspaceName;

  @override
  ConsumerState<_ReviewItem> createState() => _ReviewItemState();
}

class _ReviewItemState extends ConsumerState<_ReviewItem> {
  late ItemDraft _draft = widget.draft;

  /// The workspace that was named and does not exist yet.
  String? _newWorkspace;
  bool _createWorkspace = true;

  @override
  void initState() {
    super.initState();
    _findWorkspace();
  }

  Future<void> _findWorkspace() async {
    final name = widget.workspaceName;
    if (name == null) return;
    final workspace = await ref.read(captureSaverProvider).findWorkspace(name);
    if (!mounted) return;
    setState(() {
      if (workspace == null) {
        _newWorkspace = name;
      } else {
        _draft = _draft.copyWith(workspaceId: workspace.id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final newWorkspace = _draft.workspaceId == null ? _newWorkspace : null;
    final missing = _draft.missing;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Title('Is this right?'),
        ItemForm(
          draft: _draft,
          onChanged: (draft) {
            setState(() => _draft = draft);
            ref.read(correctedReviewProvider.notifier).state = widget.review;
          },
        ),
        if (newWorkspace != null)
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: Text('Create the workspace “$newWorkspace”'),
            value: _createWorkspace,
            onChanged: (on) => setState(() => _createWorkspace = on!),
          ),
        const SizedBox(height: Gaps.l),
        FilledButton(
          onPressed: missing != null
              ? null
              : () => ref.read(captureProvider.notifier).confirm((saver, id) =>
                  saver.saveReviewed(_draft.named,
                      id: id,
                      newWorkspace: _createWorkspace ? newWorkspace : null)),
          child: Text(missing ?? 'Save'),
        ),
      ],
    );
  }
}

class _ReviewWorkspace extends ConsumerWidget {
  const _ReviewWorkspace(this.name);

  final String name;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Title('Create the workspace “$name”?'),
          FilledButton(
            onPressed: () => ref
                .read(captureProvider.notifier)
                .confirm((saver, _) => saver.createWorkspace(name)),
            child: const Text('Create'),
          ),
        ],
      );
}

class _ReviewDeleteItem extends ConsumerStatefulWidget {
  const _ReviewDeleteItem(this.name, {required this.canBeNew});

  final String name;

  /// The words can also mean something to do.
  final bool canBeNew;

  @override
  ConsumerState<_ReviewDeleteItem> createState() => _ReviewDeleteItemState();
}

class _ReviewDeleteItemState extends ConsumerState<_ReviewDeleteItem> {
  static const _shown = 8;

  late final Future<List<Item>> _matches =
      ref.read(captureSaverProvider).findItems(widget.name);

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _matches,
        builder: (context, snapshot) {
          final items = snapshot.data;
          if (items == null) return const SizedBox(height: 80);
          if (items.isEmpty) {
            return _Title('Nothing is called “${widget.name}”');
          }
          final now = ref.watch(nowProvider);
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Title('Which one should go?'),
              CardGroup(children: [
                for (final item in items.take(_shown))
                  ListTile(
                    leading: Icon(item.type.icon),
                    title: Text(item.title),
                    subtitle: switch (
                        whenLabel(item, now: now, text: context.timeText)) {
                      null => null,
                      final time => Text(time),
                    },
                    trailing: Icon(AppIcons.delete,
                        color: Theme.of(context).colorScheme.error,
                        semanticLabel: 'Delete'),
                    onTap: () => ref
                        .read(captureProvider.notifier)
                        .confirm((saver, _) => saver.deleteItem(item)),
                  ),
              ]),
              if (items.length > _shown)
                Padding(
                  padding: const EdgeInsets.only(top: Gaps.m),
                  child: Text(
                      'And ${items.length - _shown} more. Say the name more '
                      'exactly to see them.',
                      style: Theme.of(context).textTheme.bodySmall),
                ),
              if (widget.canBeNew) ...[
                const SizedBox(height: Gaps.l),
                OutlinedButton(
                  onPressed: ref.read(captureProvider.notifier).reviewAsNew,
                  child: const Text('None, save it as a task'),
                ),
              ],
            ],
          );
        },
      );
}

class _ReviewDeleteWorkspace extends ConsumerStatefulWidget {
  const _ReviewDeleteWorkspace(this.name);

  final String name;

  @override
  ConsumerState<_ReviewDeleteWorkspace> createState() =>
      _ReviewDeleteWorkspaceState();
}

class _ReviewDeleteWorkspaceState
    extends ConsumerState<_ReviewDeleteWorkspace> {
  late final Future<(Workspace?, int)> _match = _find();

  Future<(Workspace?, int)> _find() async {
    final workspace =
        await ref.read(captureSaverProvider).findWorkspace(widget.name);
    if (workspace == null) return (null, 0);
    final count =
        await ref.read(databaseProvider).workspaceDao.countItems(workspace.id);
    return (workspace, count);
  }

  @override
  Widget build(BuildContext context) => FutureBuilder(
        future: _match,
        builder: (context, snapshot) {
          final data = snapshot.data;
          if (data == null) return const SizedBox(height: 80);
          final (workspace, count) = data;
          if (workspace == null) {
            return _Title('There is no workspace “${widget.name}”');
          }
          void delete({required bool withItems}) =>
              ref.read(captureProvider.notifier).confirm((saver, _) =>
                  saver.deleteWorkspace(workspace, withItems: withItems));
          final colors = Theme.of(context).colorScheme;
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _Title('Delete this workspace?'),
              Card(
                child: ListTile(
                  leading: WorkspaceBadge.of(workspace),
                  title: Text(workspace.name),
                  subtitle: Text(switch (count) {
                    0 => 'Empty',
                    1 => 'One item',
                    _ => '$count items',
                  }),
                ),
              ),
              const SizedBox(height: Gaps.l),
              FilledButton(
                onPressed: () => delete(withItems: false),
                child: Text(count == 0 ? 'Delete' : 'Delete, keep the items'),
              ),
              if (count > 0) ...[
                const SizedBox(height: Gaps.s),
                OutlinedButton(
                  style:
                      OutlinedButton.styleFrom(foregroundColor: colors.error),
                  onPressed: () => delete(withItems: true),
                  child: const Text('Delete with everything in it'),
                ),
              ],
            ],
          );
        },
      );
}

class _CannotDo extends ConsumerWidget {
  const _CannotDo(this.text);

  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Notice(
            icon: AppIcons.help,
            title: 'AURA cannot answer that',
            text: 'It saves tasks, events, alarms and notes. '
                'You said: “$text”',
          ),
          FilledButton(
            onPressed: () =>
                ref.read(captureProvider.notifier).saveAsNote(text),
            child: const Text('Save as a note'),
          ),
        ],
      );
}
