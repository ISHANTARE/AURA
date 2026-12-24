import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../reminders/presentation/notification_question.dart';
import '../domain/item_draft.dart';
import '../domain/item_time.dart';
import 'item_form.dart';
import 'item_look.dart';

/// Types in a new item by hand.
class NewItemScreen extends ConsumerStatefulWidget {
  const NewItemScreen({
    super.key,
    this.type = ItemType.task,
    this.day,
    this.workspaceId,
  });

  final ItemType type;
  final DateTime? day;
  final String? workspaceId;

  @override
  ConsumerState<NewItemScreen> createState() => _NewItemScreenState();
}

class _NewItemScreenState extends ConsumerState<NewItemScreen> {
  late ItemDraft _draft = ItemDraft(
    type: widget.type,
    title: '',
    time: widget.day,
    allDay: widget.day != null,
    workspaceId: widget.workspaceId,
  );
  bool _isSaving = false;

  bool get _hasText =>
      _draft.title.trim().isNotEmpty ||
      (_draft.notes?.trim().isNotEmpty ?? false);

  /// What is missing, or null if the item can be saved.
  String? get _missing => switch (_draft.type) {
        ItemType.alarm =>
          _draft.time == null ? 'Choose a time for the alarm' : null,
        ItemType.note => _hasText ? null : 'Write something first',
        _ => _draft.title.trim().isEmpty ? 'Give it a name first' : null,
      };

  Future<void> _save() async {
    if (_isSaving) return;
    if (_missing case final missing?) return showDone(context, missing);
    setState(() => _isSaving = true);
    var draft = _draft;
    if (draft.title.trim().isEmpty) {
      draft = draft.copyWith(
          title: draft.type == ItemType.alarm
              ? 'Alarm'
              : draft.notes!.trim().split('\n').first);
    }
    final now = ref.read(nowProvider);
    final text = context.timeText;
    final service = ref.read(itemServiceProvider);
    final item = await attempt(context, () => service.create(draft));
    if (!mounted) return;
    if (item == null) return setState(() => _isSaving = false);
    if (item.reminderMayCome) await askForNotifications(context);
    if (!mounted) return;
    final when = whenLabel(item, now: now, text: text);
    showDone(context, when == null ? 'Saved' : 'Saved for $when',
        undo: () => service.undoCreate(item.id));
    context.pop();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_hasText || _isSaving,
        onPopInvokedWithResult: (didPop, _) async {
          if (didPop) return;
          // A note has no "Save" in most apps, so leaving it saves it.
          if (_draft.type == ItemType.note) return _save();
          final leave = await confirm(context,
              title: 'Discard this ${_draft.type.label.toLowerCase()}?',
              text: 'It has not been saved yet.',
              action: 'Discard',
              cancel: 'Keep editing');
          if (!leave || !context.mounted) return;
          setState(() => _isSaving = true);
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (context.mounted) context.pop();
          });
        },
        child: Scaffold(
          appBar: AppBar(
            title: Text('New ${_draft.type.label.toLowerCase()}'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: Gaps.s),
                child: TextButton(
                  onPressed: _isSaving ? null : _save,
                  child: const Text('Save'),
                ),
              ),
            ],
          ),
          body: PageList(
            children: [
              const SizedBox(height: Gaps.s),
              ItemForm(
                draft: _draft,
                autofocus: widget.type != ItemType.alarm,
                onChanged: (draft) => setState(() => _draft = draft),
              ),
            ],
          ),
        ),
      );
}
