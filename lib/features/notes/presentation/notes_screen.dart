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
import '../../items/domain/item_time.dart';
import '../../items/presentation/item_actions.dart';

class NotesScreen extends ConsumerWidget {
  const NotesScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    void add() => context.push('/new?type=note');
    return Scaffold(
      appBar: AppBar(
        titleSpacing: Gaps.l,
        title: const Caps('Notes'),
      ),
      body: Live(ref.watch(itemsProvider), builder: (items) {
        // The list comes with the last change first.
        final notes = items.where((i) => i.type == ItemType.note).toList();
        if (notes.isEmpty) {
          return Notice(
            icon: AppIcons.note,
            title: 'No notes',
            text: 'Say “Note that …”, write one, or share something with AURA '
                'from another app.',
            action:
                OutlinedButton(onPressed: add, child: const Text('New note')),
          );
        }
        return PageList(
          bottom: Gaps.fab,
          children: [
            for (final note in notes)
              Padding(
                padding: const EdgeInsets.only(top: Gaps.m),
                child: NoteCard(note, key: ValueKey(note.id)),
              ),
          ],
        );
      }),
    );
  }
}

class NoteCard extends ConsumerWidget {
  const NoteCard(this.note, {super.key});

  final Item note;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final workspace = ref.watch(workspaceByIdProvider(note.workspaceId));
    final changed = DateTime.fromMillisecondsSinceEpoch(note.updatedAt);
    final text = note.notes?.trim() ?? '';
    return Card(
      child: InkWell(
        onTap: () => context.push('/item/${note.id}'),
        onLongPress: () => showItemMenu(context, ref, note),
        child: Padding(
          padding: const EdgeInsets.all(Gaps.l),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  TintedIcon(AppIcons.note, color: theme.colorScheme.primary),
                  const SizedBox(width: Gaps.m),
                  Expanded(
                    child: Text(note.title,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleMedium),
                  ),
                ],
              ),
              if (text.isNotEmpty && text != note.title) ...[
                const SizedBox(height: Gaps.s),
                Text(text,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodyMedium
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)),
              ],
              const SizedBox(height: Gaps.s),
              Text(
                [
                  context.timeText.day(changed, now: ref.watch(nowProvider)),
                  if (workspace != null) workspace.name,
                ].join(' · '),
                style: theme.textTheme.labelSmall,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
