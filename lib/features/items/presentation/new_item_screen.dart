import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/navigation/leave_guard.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../database/app_database.dart';
import '../../capture/domain/waiting_captures.dart';
import '../../capture/presentation/capture_controller.dart';
import '../../reminders/presentation/notification_question.dart';
import '../domain/item_draft.dart';
import '../domain/item_service.dart';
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
  late final ItemService _service;
  late final WaitingCaptures _waiting;
  late final AppLifecycleListener _lifecycle;
  Future<bool>? _saving;
  bool _isSaved = false;

  /// Saved, and only here because another page lies on top.
  bool _isFinished = false;

  /// The note that was saved while the user was away from the app.
  Future<Item>? _kept;

  /// Takes the words of anything else out of Home again.
  Future<Undo>? _throwAway;

  @override
  void initState() {
    super.initState();
    _service = ref.read(itemServiceProvider);
    _waiting = ref.read(waitingCapturesProvider);
    _lifecycle = AppLifecycleListener(onHide: _keep, onShow: _isBack);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if ((ModalRoute.of(context)?.isCurrent ?? false) && _isFinished) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) closePage(context);
      });
    }
  }

  Future<void> _saveAndClose() async {
    if (!await _save() || !mounted) return;
    _isFinished = true;
    closePage(context);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    if (!_isSaved) _dropKept().ignore();
    super.dispose();
  }

  String get _words =>
      [_draft.title.trim(), _draft.notes?.trim() ?? ''].join('\n').trim();

  /// Whether leaving would lose something.
  bool get _isTouched =>
      _words.isNotEmpty ||
      _draft.type != ItemType.note &&
          (_draft.time != widget.day ||
              _draft.recurrence != null ||
              _draft.reminders != null ||
              _draft.workspaceId != widget.workspaceId ||
              _draft.priority != ItemPriority.medium ||
              (_draft.place?.trim().isNotEmpty ?? false));

  /// Returns whether it is saved. Pressing twice saves once.
  Future<bool> _save() =>
      _saving ??= _trySave().whenComplete(() => _saving = null);

  Future<bool> _trySave() async {
    if (_draft.missing case final missing?) {
      showDone(context, missing);
      return false;
    }
    setState(() {});
    final now = ref.read(nowProvider);
    final text = context.timeText;
    final item = await attempt(context, _store);
    if (!mounted) return false;
    if (item == null) {
      setState(() {});
      return false;
    }
    _isSaved = true;
    await askForReminders(context, item);
    if (!mounted) return false;
    final when = whenLabel(item, now: now, text: text);
    final problem = noReminderText(_draft, now: now, text: text);
    showDone(
        context,
        [
          if (when == null) 'Saved' else 'Saved · $when',
          if (problem != null) problem,
        ].join('. '),
        undo: () => _service.undoCreate(item.id));
    return true;
  }

  Future<Item> _store() async {
    final draft = _draft.named;
    final kept = await _kept;
    if (kept == null) return _service.create(draft);
    await _service.edit(kept.id, draft);
    return (await ref.read(databaseProvider).itemDao.getById(kept.id))!;
  }

  /// Android may end an app that is out of sight. A note is saved then, as it
  /// is when it is left. The words of anything else wait on Home.
  void _keep() {
    if (_words.isEmpty || _saving != null || _isSaved) return;
    // If it fails, the user is still here to save it.
    if (_draft.type == ItemType.note) {
      _kept = _store()..ignore();
    } else {
      _throwAway = _waiting.keep(_words, DateTime.now())..ignore();
    }
  }

  Future<void> _isBack() async {
    final throwAway = _throwAway;
    _throwAway = null;
    await (await throwAway)?.call();
  }

  Future<void> _dropKept() async {
    if (await _kept case final kept?) await _service.undoCreate(kept.id);
  }

  Future<bool> _mayLeave() async =>
      _saving != null || _draft.type == ItemType.note
          // A note has no "Save" in most apps, so leaving it saves it.
          ? _save()
          : confirm(context,
              title: _draft.discardQuestion,
              text: 'It has not been saved yet.',
              action: 'Discard',
              cancel: 'Keep editing');

  @override
  Widget build(BuildContext context) => LeaveGuard(
        isUnsaved: _isTouched && !_isSaved,
        onLeave: _mayLeave,
        child: Scaffold(
          appBar: AppBar(
            title: Caps('New ${_draft.type.label.toLowerCase()}'),
            actions: [
              Padding(
                padding: const EdgeInsets.only(right: Gaps.s),
                child: TextButton(
                  onPressed: _saving != null ? null : _saveAndClose,
                  child: const Caps('Save'),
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
