import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// Tells the user what happened, with a way back if there is one.
void showDone(
  BuildContext context,
  String message, {
  Future<void> Function()? undo,
}) =>
    _show(ScaffoldMessenger.of(context), message, undo);

/// Runs [change] and offers to take it back. [warning] looks afterwards
/// whether there is something else to say.
///
/// The row that was tapped is often gone when the change is saved, so nothing
/// here needs [context] afterwards.
Future<void> changeWithUndo(
  BuildContext context,
  String message,
  Future<Future<void> Function()> Function() change, {
  Future<String?> Function()? warning,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  final undo = await _guard(messenger, change);
  final also = undo == null ? null : await warning?.call();
  if (undo == null || !messenger.mounted) return;
  _show(messenger, also == null ? message : '$message. $also', undo);
}

void _show(
  ScaffoldMessengerState messenger,
  String message,
  Future<void> Function()? undo,
) {
  final textScale = MediaQuery.textScalerOf(messenger.context).scale(1);
  // Large text needs more lines, but not more than half of the screen.
  final half = MediaQuery.sizeOf(messenger.context).height / 2;
  final lines = (half / (20 * textScale)).floor().clamp(4, 8);
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message, maxLines: lines, overflow: TextOverflow.ellipsis),
      // Flutter does not count large text here, and would squeeze the message
      // into a narrow column beside "Undo".
      actionOverflowThreshold: (.25 / textScale).clamp(0, 1),
      duration: Duration(seconds: undo == null ? 5 : 8),
      action: undo == null
          ? null
          : SnackBarAction(
              label: 'Undo',
              onPressed: () => _guard(messenger, undo),
            ),
    ));
}

/// Runs what a button does. If it fails, says so instead of doing nothing.
Future<T?> attempt<T>(BuildContext context, Future<T> Function() action) =>
    _guard(ScaffoldMessenger.of(context), action);

Future<T?> _guard<T>(
  ScaffoldMessengerState messenger,
  Future<T> Function() action,
) async {
  try {
    return await action();
  } catch (e, stack) {
    FlutterError.reportError(FlutterErrorDetails(
      exception: e,
      stack: stack,
      library: 'AURA',
      silent: kReleaseMode,
    ));
    if (messenger.mounted) {
      messenger
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            content: Text('That did not work. Please try again.')));
    }
    return null;
  }
}

/// Asks before something that matters. Closing the dialog means no.
Future<bool> confirm(
  BuildContext context, {
  required String title,
  required String text,
  required String action,
  String cancel = 'Cancel',
  bool isDangerous = false,
}) async {
  final colors = Theme.of(context).colorScheme;
  final answer = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: SingleChildScrollView(child: Text(text)),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: Text(cancel),
        ),
        FilledButton(
          style: isDangerous
              ? FilledButton.styleFrom(
                  backgroundColor: colors.error,
                  foregroundColor: colors.onError,
                )
              : null,
          onPressed: () => Navigator.pop(context, true),
          child: Text(action),
        ),
      ],
    ),
  );
  return answer ?? false;
}

/// Says something in a sheet, where a message at the bottom would be hidden.
Future<void> tell(BuildContext context, String text) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        content: SingleChildScrollView(child: Text(text)),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context), child: const Text('OK')),
        ],
      ),
    );

/// A name for a field, which a screen reader also says when it is filled in.
class Named extends StatelessWidget {
  const Named(this.name, {super.key, required this.child});

  final String name;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(label: name, child: child);
}

/// What a list shows when there is nothing in it, or when it failed.
class Notice extends StatelessWidget {
  const Notice({
    super.key,
    required this.icon,
    required this.title,
    this.text,
    this.action,
  });

  final IconData icon;
  final String title;
  final String? text;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Gaps.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 72,
              height: 72,
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: colors.outlineVariant, width: 1.5),
              ),
              child: Icon(icon, size: 32, color: colors.primary),
            ),
            const SizedBox(height: Gaps.xl),
            Text(title,
                style: theme.textTheme.titleLarge, textAlign: TextAlign.center),
            if (text case final text?) ...[
              const SizedBox(height: Gaps.s),
              Text(text,
                  style: theme.textTheme.bodyMedium
                      ?.copyWith(color: colors.onSurfaceVariant),
                  textAlign: TextAlign.center),
            ],
            if (action case final action?) ...[
              const SizedBox(height: Gaps.l),
              action,
            ],
          ],
        ),
      ),
    );
  }
}
