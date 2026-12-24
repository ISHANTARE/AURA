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

/// Runs [change] and offers to take it back.
///
/// The row that was tapped is often gone when the change is saved, so nothing
/// here needs [context] afterwards.
Future<void> changeWithUndo(
  BuildContext context,
  String message,
  Future<Future<void> Function()> Function() change,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final undo = await _guard(messenger, change);
  if (undo != null && messenger.mounted) _show(messenger, message, undo);
}

void _show(
  ScaffoldMessengerState messenger,
  String message,
  Future<void> Function()? undo,
) {
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 5),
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
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Gaps.xxl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 40, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(height: Gaps.l),
            Text(title,
                style: theme.textTheme.titleMedium,
                textAlign: TextAlign.center),
            if (text case final text?) ...[
              const SizedBox(height: Gaps.xs),
              Text(text,
                  style: theme.textTheme.bodySmall,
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
