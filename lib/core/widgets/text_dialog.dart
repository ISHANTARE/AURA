import 'package:flutter/material.dart';

import '../navigation/leave_guard.dart';
import 'feedback.dart';

/// Lets the user change one line of text. Returns null if they do not.
///
/// If it may not be empty, [ifEmpty] says so.
Future<String?> askForText(
  BuildContext context, {
  required String title,
  required String current,
  String? ifEmpty,
  int? maxLength,
  TextCapitalization capitalization = TextCapitalization.sentences,
}) =>
    showDialog<String>(
      context: context,
      builder: (_) => _TextDialog(
        title: title,
        current: current,
        ifEmpty: ifEmpty,
        maxLength: maxLength,
        capitalization: capitalization,
      ),
    );

class _TextDialog extends StatefulWidget {
  const _TextDialog({
    required this.title,
    required this.current,
    required this.ifEmpty,
    required this.maxLength,
    required this.capitalization,
  });

  final String title;
  final String current;
  final String? ifEmpty;
  final int? maxLength;
  final TextCapitalization capitalization;

  @override
  State<_TextDialog> createState() => _TextDialogState();
}

class _TextDialogState extends State<_TextDialog> {
  late final _controller = TextEditingController(text: widget.current);
  bool _isMissing = false;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _save() {
    final text = _controller.text.trim();
    if (text.isEmpty && widget.ifEmpty != null) {
      setState(() => _isMissing = true);
    } else {
      closePage(context, text);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Beside a keyboard, a phone on its side has room for little else.
    final isLow = MediaQuery.sizeOf(context).height -
            MediaQuery.viewInsetsOf(context).bottom <
        280;
    return LeaveGuard(
      isUnsaved: _controller.text.trim() != widget.current.trim(),
      onLeave: () => confirm(context,
          title: 'Discard your change?',
          text: 'It has not been saved yet.',
          action: 'Discard',
          cancel: 'Keep editing'),
      child: AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 40, vertical: 8),
        title: isLow ? null : Text(widget.title),
        content: Named(widget.title,
            child: TextField(
              controller: _controller,
              autofocus: true,
              maxLength: widget.maxLength,
              textCapitalization: widget.capitalization,
              decoration: InputDecoration(
                  hintText: widget.title,
                  counterText: '',
                  errorText: _isMissing ? widget.ifEmpty : null),
              onChanged: (_) => setState(() => _isMissing = false),
              onSubmitted: (_) => _save(),
            )),
        actions: [
          TextButton(
              onPressed: () => closePage(context), child: const Text('Cancel')),
          FilledButton(onPressed: _save, child: const Text('Save')),
        ],
      ),
    );
  }
}
