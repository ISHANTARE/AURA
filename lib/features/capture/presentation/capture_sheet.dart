import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:permission_handler/permission_handler.dart';

import '../../../core/navigation/leave_guard.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../core/widgets/orb.dart';
import '../../../database/app_database.dart';
import '../../items/domain/item_draft.dart';
import '../../items/domain/item_service.dart';
import '../../items/presentation/item_look.dart';
import '../../reminders/presentation/notification_question.dart';
import '../domain/capture_saver.dart';
import '../domain/capture_consent.dart';
import 'capture_controller.dart';
import 'capture_review.dart';

/// Opens the capture sheet over the app and starts to listen, or sorts a
/// capture that has been [waiting].
Future<void> showCaptureSheet(BuildContext context,
    {OfflineQueue? waiting}) async {
  Future<Undo?>? kept;
  final saved = await showSheet<Saved>(
    context,
    holdsWork: true,
    builder: (_) => Consumer(
      builder: (sheet, ref, _) => LeaveGuard(
        isUnsaved: ref.watch(isCorrectedProvider),
        onLeave: () => mayLoseCorrections(sheet),
        child: PopScope<Saved>(
          onPopInvokedWithResult: (didPop, saved) {
            if (didPop && saved == null) {
              kept = ref.read(captureProvider.notifier).leave();
            }
          },
          // A notification may have closed the sheet in the meantime.
          child: CaptureSheet(
            waiting: waiting,
            onSaved: (saved) => closePage(sheet, saved),
            onClose: () => closePage(sheet),
          ),
        ),
      ),
    ),
  );
  if (saved == null) {
    final throwAway = await kept;
    if (throwAway != null && context.mounted) {
      showDone(context, 'Kept on Home, to finish later', undo: throwAway);
    }
    return;
  }
  if (!context.mounted) return;
  showDone(context, savedMessage(context, saved), undo: saved.undo);
}

/// "Saved: Buy milk · Tomorrow, 17:00".
String savedMessage(BuildContext context, Saved saved) {
  final item = saved.item;
  if (item == null) return saved.message ?? 'Done';
  final (now, text) = (DateTime.now(), context.timeText);
  final when = whenLabel(item, now: now, text: text);
  final problem = noReminderText(ItemDraft.of(item, reminders: saved.reminders),
      now: now, text: text);
  return 'Saved: ${item.title}${when == null ? '' : ' · $when'}'
      '${problem == null ? '' : '. $problem'}';
}

/// Speak or type, and see what AURA made of it.
class CaptureSheet extends ConsumerStatefulWidget {
  const CaptureSheet({
    super.key,
    this.waiting,
    required this.onSaved,
    required this.onClose,
  });

  final OfflineQueue? waiting;

  final ValueChanged<Saved> onSaved;
  final VoidCallback onClose;

  @override
  ConsumerState<CaptureSheet> createState() => _CaptureSheetState();
}

class _CaptureSheetState extends ConsumerState<CaptureSheet> {
  late final AppLifecycleListener _lifecycle;

  @override
  void initState() {
    super.initState();
    final controller = ref.read(captureProvider.notifier);
    _lifecycle = AppLifecycleListener(
        onHide: controller.hide, onShow: () => controller.show().ignore());
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      final waiting = widget.waiting;
      waiting == null ? controller.listen() : controller.sort(waiting);
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  Future<void> _finish(Saved saved) async {
    if (saved.item case final item?) await askForReminders(context, item);
    if (mounted) widget.onSaved(saved);
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(captureProvider, (_, state) {
      if (state case CaptureSaved(:final saved)) _finish(saved);
    });
    final state = ref.watch(captureProvider);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Gaps.l, 0, Gaps.l,
            Gaps.l + MediaQuery.viewInsetsOf(context).bottom),
        child: PageWidth(
          child: AnimatedSize(
            duration: const Duration(milliseconds: 180),
            alignment: Alignment.topCenter,
            child: switch (state) {
              CapturePreparing() => const SizedBox(height: 240),
              CaptureReady() => _Ready(state, key: ValueKey(state)),
              CaptureListening(:final text) => _Listening(text),
              CaptureReading(:final text) => _Reading(text),
              CaptureReview() => CaptureReviewView(state, key: ValueKey(state)),
              CaptureSaved() => const SizedBox(height: 120),
              CaptureWaits(:final text) =>
                _Waits(text, onClose: widget.onClose),
            },
          ),
        ),
      ),
    );
  }
}

/// A line of text above whatever comes next.
class _Heading extends StatelessWidget {
  const _Heading(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Semantics(
        header: true,
        liveRegion: true,
        child: Text(text, style: Theme.of(context).textTheme.titleLarge),
      );
}

class _Ready extends ConsumerStatefulWidget {
  const _Ready(this.state, {super.key});

  final CaptureReady state;

  @override
  ConsumerState<_Ready> createState() => _ReadyState();
}

class _ReadyState extends ConsumerState<_Ready> {
  late final _text = TextEditingController(text: widget.state.text);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _send() {
    if (_text.text.trim().isEmpty) return;
    unawaited(ref.read(captureProvider.notifier).submit(_text.text));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final controller = ref.read(captureProvider.notifier);
    final problem = widget.state.problem;
    if (widget.state.needsConsent) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Heading('Speak to AURA?'),
          const SizedBox(height: Gaps.m),
          Text(CaptureConsent.disclosure, style: theme.textTheme.bodyMedium),
          const SizedBox(height: Gaps.xl),
          FilledButton(
            onPressed: controller.agreeAndListen,
            child: const Text('Agree and speak'),
          ),
          const SizedBox(height: Gaps.s),
          TextButton(
            onPressed: () => controller.edit(controller.draft),
            child: const Text('Type instead'),
          ),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('What should AURA remember?'),
        if (problem != null) ...[
          const SizedBox(height: Gaps.s),
          Text(problem,
              style: theme.textTheme.bodyMedium
                  ?.copyWith(color: StatusColors.of(context).warning)),
          if (widget.state.isRefused)
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => attempt(context, openAppSettings),
                child: const Text('Open settings'),
              ),
            ),
        ],
        const SizedBox(height: Gaps.l),
        Named('What should AURA remember?',
            child: TextField(
              controller: _text,
              autofocus: problem == null,
              textCapitalization: TextCapitalization.sentences,
              textInputAction: TextInputAction.send,
              minLines: 1,
              maxLines: 6,
              keyboardType: TextInputType.text,
              decoration: const InputDecoration(
                  hintText: 'Call the dentist tomorrow at 10'),
              onChanged: (text) => setState(() => controller.draft = text),
              onSubmitted: (_) => _send(),
            )),
        const SizedBox(height: Gaps.l),
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: controller.listen,
                icon: const Icon(AppIcons.mic),
                label: const Text('Speak'),
              ),
            ),
            const SizedBox(width: Gaps.m),
            Expanded(
              child: FilledButton(
                onPressed: _text.text.trim().isEmpty ? null : _send,
                child: const Text('Save'),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

class _Listening extends ConsumerWidget {
  const _Listening(this.text);

  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final controller = ref.read(captureProvider.notifier);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const _Heading('Listening'),
        const SizedBox(height: Gaps.s),
        ConstrainedBox(
          // Many words scroll, so that the button below stays in sight.
          constraints: BoxConstraints(
              maxHeight: MediaQuery.sizeOf(context).height * .35),
          child: SingleChildScrollView(
            // The latest are at the end.
            reverse: true,
            child: SizedBox(
              width: double.infinity,
              child: Text(
                text.isEmpty ? '“Call the dentist tomorrow at 10”' : text,
                style: text.isEmpty
                    ? theme.textTheme.bodyLarge
                        ?.copyWith(color: theme.colorScheme.onSurfaceVariant)
                    : theme.textTheme.titleMedium,
              ),
            ),
          ),
        ),
        const SizedBox(height: Gaps.xl),
        Center(child: _LiveOrb(onTap: controller.stopListening)),
        const SizedBox(height: Gaps.s),
        // Large text needs the room for the button below.
        if (MediaQuery.textScalerOf(context).scale(1) <= 1.3)
          ExcludeSemantics(
            child: Text('Tap the orb when you have finished',
                textAlign: TextAlign.center, style: theme.textTheme.bodySmall),
          ),
        const SizedBox(height: Gaps.s),
        TextButton(
          onPressed: () => controller.edit(text),
          child: const Text('Type instead'),
        ),
      ],
    );
  }
}

/// Grows with the voice. Tap when finished.
class _LiveOrb extends ConsumerWidget {
  const _LiveOrb({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final level = ref.watch(microphoneLevelProvider);
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      button: true,
      label: 'Finish speaking',
      excludeSemantics: true,
      onTap: onTap,
      child: SizedBox.square(
        dimension: 120,
        child: Stack(
          alignment: Alignment.center,
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 120),
              width: 76 + 44 * level,
              height: 76 + 44 * level,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: colors.primary.withAlpha(60),
              ),
            ),
            GestureDetector(onTap: onTap, child: const Orb(size: 76)),
          ],
        ),
      ),
    );
  }
}

class _Reading extends ConsumerWidget {
  const _Reading(this.text);

  final String text;

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Heading('One moment'),
          const SizedBox(height: Gaps.s),
          Text(text, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: Gaps.xl),
          const LinearProgressIndicator(),
          const SizedBox(height: Gaps.l),
          TextButton(
            onPressed: () => ref.read(captureProvider.notifier).edit(text),
            child: const Text('Cancel'),
          ),
        ],
      );
}

class _Waits extends StatelessWidget {
  const _Waits(this.text, {required this.onClose});

  final String text;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _Heading('Kept for later'),
          const SizedBox(height: Gaps.s),
          Text(text, style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: Gaps.s),
          Text(
            'There is no connection. AURA will sort it when you open the app '
            'with one. Until then you find it on Home, without a reminder.',
            style: Theme.of(context).textTheme.bodyMedium,
          ),
          const SizedBox(height: Gaps.xl),
          FilledButton(onPressed: onClose, child: const Text('Close')),
        ],
      );
}
