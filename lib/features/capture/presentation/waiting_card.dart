import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_icons.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import 'capture_controller.dart';
import 'capture_sheet.dart';

/// Captures made without a connection, on Home.
class WaitingCard extends ConsumerWidget {
  const WaitingCard({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final waiting = ref.watch(waitingListProvider).valueOrNull ?? const [];
    if (waiting.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle('Not sorted yet',
            icon: AppIcons.offline, count: waiting.length),
        CardGroup(children: [
          for (final capture in waiting)
            ListTile(
              key: ValueKey(capture.id),
              leading: Icon(switch (capture.status) {
                'review' || 'failed' || 'settings' => AppIcons.help,
                _ => AppIcons.offline,
              }),
              title: Text(capture.content,
                  maxLines: 3, overflow: TextOverflow.ellipsis),
              subtitle: Text(switch (capture.status) {
                'review' => 'Tap to check it',
                'failed' => 'The AI did not answer. Tap to sort it yourself',
                'settings' =>
                  'The AI refused. Check its settings, or tap to sort it '
                      'yourself',
                _ => 'Waits for a connection',
              }),
              trailing: IconAction(
                'Delete “${capture.content}”',
                AppIcons.close,
                size: 20,
                onPressed: () => changeWithUndo(context, 'Deleted',
                    () => ref.read(waitingCapturesProvider).remove(capture)),
              ),
              onTap: () => showCaptureSheet(context, waiting: capture),
            ),
        ]),
      ],
    );
  }
}
