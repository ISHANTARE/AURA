import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/platform/files_channel.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../database/app_database.dart';
import '../domain/item_draft.dart';
import '../domain/item_service.dart';
import '../domain/item_time.dart';
import 'item_actions.dart';
import 'item_form.dart';
import 'item_look.dart';

/// The saved item together with its reminders, so that both arrive at once.
final _itemProvider =
    StreamProvider.autoDispose.family<(Item, Set<int>)?, String>((ref, id) {
  final dao = ref.watch(databaseProvider).itemDao;
  return dao.watchById(id).asyncMap((item) async => item == null
      ? null
      : (item, (await dao.reminderMinutes(id).get()).toSet()));
});

final _stepsProvider = StreamProvider.autoDispose.family<List<Item>, String>(
    (ref, id) => ref.watch(databaseProvider).itemDao.subtasks(id).watch());

final _attachmentsProvider = StreamProvider.autoDispose
    .family<List<Attachment>, String>((ref, id) =>
        ref.watch(databaseProvider).itemDao.attachmentsOf(id).watch());

final _doneCountProvider = StreamProvider.autoDispose.family<int, String>(
    (ref, id) => ref.watch(databaseProvider).itemDao.watchCompletionCount(id));

/// A saved item. Changes are saved while the user makes them.
class ItemScreen extends ConsumerStatefulWidget {
  const ItemScreen(this.id, {super.key});

  final String id;

  @override
  ConsumerState<ItemScreen> createState() => _ItemScreenState();
}

class _ItemScreenState extends ConsumerState<ItemScreen> {
  (Item, Set<int>)? _last;

  @override
  Widget build(BuildContext context) {
    final saved = ref.watch(_itemProvider(widget.id));
    // Deleting an item closes this page. Until it is gone, it stays as it was.
    final value = _last = saved.valueOrNull ?? _last;
    if (value == null && saved.hasValue) {
      return Scaffold(
        appBar: AppBar(),
        body: const Notice(
          icon: Icons.search_off,
          title: 'This item no longer exists',
        ),
      );
    }
    return value == null
        ? Scaffold(
            appBar: AppBar(),
            body: Live(saved, builder: (_) => const SizedBox.shrink()),
          )
        : _ItemEditor(item: value.$1, reminders: value.$2);
  }
}

class _ItemEditor extends ConsumerStatefulWidget {
  const _ItemEditor({required this.item, required this.reminders});

  final Item item;
  final Set<int> reminders;

  @override
  ConsumerState<_ItemEditor> createState() => _ItemEditorState();
}

class _ItemEditorState extends ConsumerState<_ItemEditor> {
  late ItemDraft _draft = _saved;
  late final ItemService _service;
  late final AppLifecycleListener _lifecycle;
  Timer? _timer;

  ItemDraft get _saved =>
      ItemDraft.of(widget.item, reminders: widget.reminders);

  @override
  void initState() {
    super.initState();
    _service = ref.read(itemServiceProvider);
    _lifecycle = AppLifecycleListener(onInactive: _saveNow);
  }

  @override
  void didUpdateWidget(_ItemEditor old) {
    super.didUpdateWidget(old);
    // Follow changes made elsewhere, unless the user is just typing.
    if (_timer == null) _draft = _saved;
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _saveNow();
    super.dispose();
  }

  void _change(ItemDraft draft) {
    setState(() => _draft = draft);
    _timer?.cancel();
    _timer = Timer(const Duration(milliseconds: 600), _saveNow);
  }

  /// Without a time, an alarm cannot be saved. The old one stays until then.
  bool get _isComplete => _draft.type != ItemType.alarm || _draft.time != null;

  Future<void> _saveNow() async {
    if (_timer == null) return;
    _timer!.cancel();
    if (!_isComplete) return;
    _timer = null;
    try {
      await _service.edit(widget.item.id, _draft);
    } catch (e) {
      if (mounted) showDone(context, 'Your change could not be saved.');
    }
  }

  Future<void> _leaveAfter(Future<void> Function() action) async {
    await _saveNow();
    if (!mounted) return;
    unawaited(action());
    context.pop();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    final type = item.type;
    final theme = Theme.of(context);
    final canFinish = type == ItemType.task || type == ItemType.event;
    final alarmIsOn = item.nextRing(ref.watch(nowProvider)) != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(type.label),
        actions: [
          MenuAnchor(
            builder: (context, menu, _) => IconButton(
              tooltip: 'More',
              icon: const Icon(Icons.more_vert),
              onPressed: () => menu.isOpen ? menu.close() : menu.open(),
            ),
            menuChildren: [
              if (canFinish && item.isOpen && item.recurrence != null)
                MenuItemButton(
                  leadingIcon: const Icon(Icons.skip_next_outlined),
                  onPressed: () async {
                    await _saveNow();
                    if (!context.mounted) return;
                    await changeWithUndo(
                        context, 'Skipped', () => _service.skip(item.id));
                  },
                  child: const Text('Skip this time'),
                ),
              MenuItemButton(
                leadingIcon: const Icon(Icons.copy_outlined),
                onPressed: () async {
                  await _saveNow();
                  if (!context.mounted) return;
                  final copy =
                      await attempt(context, () => _service.duplicate(item.id));
                  if (copy != null && context.mounted) {
                    context.pushReplacement('/item/${copy.id}');
                  }
                },
                child: const Text('Duplicate'),
              ),
              MenuItemButton(
                leadingIcon: const Icon(Icons.delete_outline),
                onPressed: () =>
                    _leaveAfter(() => deleteItem(context, ref, item)),
                child: const Text('Delete'),
              ),
            ],
          ),
        ],
      ),
      body: PageList(
        children: [
          const SizedBox(height: Gaps.s),
          if (type == ItemType.alarm) ...[
            Card(
              child: SwitchListTile(
                title: Text(alarmIsOn ? 'Alarm is on' : 'Alarm is off'),
                value: alarmIsOn,
                onChanged: (on) async {
                  await _saveNow();
                  await _service.setAlarmOn(item.id, on: on);
                },
              ),
            ),
            const SizedBox(height: Gaps.m),
          ],
          ItemForm(draft: _draft, onChanged: _change),
          if (type == ItemType.task && !item.isSubtask) _Steps(item: item),
          _Attachments(itemId: item.id),
          if (item.aiTranscript case final said? when said != item.title) ...[
            const SectionTitle('You said'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: Gaps.xs),
              child:
                  SelectableText('“$said”', style: theme.textTheme.bodySmall),
            ),
          ],
          if (item.isRecurring) _DoneCount(itemId: item.id),
        ],
      ),
      bottomNavigationBar: canFinish
          ? SafeArea(
              child: Padding(
                padding:
                    const EdgeInsets.fromLTRB(Gaps.l, Gaps.s, Gaps.l, Gaps.m),
                child: item.isDone
                    ? OutlinedButton.icon(
                        onPressed: () => toggleDone(context, ref, item,
                            isDone: true, day: item.storedTime),
                        icon: const Icon(Icons.undo),
                        label: const Text('Open again'),
                      )
                    : FilledButton.icon(
                        onPressed: () => _leaveAfter(() =>
                            toggleDone(context, ref, item, isDone: false)),
                        icon: const Icon(Icons.check),
                        label: const Text('Mark as done'),
                      ),
              ),
            )
          : null,
    );
  }
}

class _DoneCount extends ConsumerWidget {
  const _DoneCount({required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final count = ref.watch(_doneCountProvider(itemId)).valueOrNull ?? 0;
    if (count == 0) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(top: Gaps.xl, left: Gaps.xs),
      child: Text('Done $count ${count == 1 ? 'time' : 'times'} so far',
          style: Theme.of(context).textTheme.bodySmall),
    );
  }
}

/// The parts of a task, each with its own checkbox.
class _Steps extends ConsumerStatefulWidget {
  const _Steps({required this.item});

  final Item item;

  @override
  ConsumerState<_Steps> createState() => _StepsState();
}

class _StepsState extends ConsumerState<_Steps> {
  final _controller = TextEditingController();
  final _focus = FocusNode();

  @override
  void dispose() {
    _controller.dispose();
    _focus.dispose();
    super.dispose();
  }

  Future<void> _add() async {
    final title = _controller.text.trim();
    if (title.isEmpty) return;
    _controller.clear();
    _focus.requestFocus();
    await attempt(
        context,
        () => ref.read(itemServiceProvider).create(ItemDraft(
              type: ItemType.task,
              title: title,
              parentId: widget.item.id,
              workspaceId: widget.item.workspaceId,
            )));
  }

  Future<void> _rename(Item step) async {
    final controller = TextEditingController(text: step.title);
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Edit step'),
        content: TextField(
          controller: controller,
          autofocus: true,
          textCapitalization: TextCapitalization.sentences,
          onSubmitted: (text) => Navigator.pop(context, text),
        ),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Cancel')),
          FilledButton(
              onPressed: () => Navigator.pop(context, controller.text),
              child: const Text('Save')),
        ],
      ),
    );
    if (title == null || title.trim().isEmpty || !mounted) return;
    await attempt(context,
        () => ref.read(itemServiceProvider).editText(step.id, title: title));
  }

  @override
  Widget build(BuildContext context) {
    final steps =
        ref.watch(_stepsProvider(widget.item.id)).valueOrNull ?? const [];
    final done = steps.where((s) => s.isDone).length;
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
            steps.isEmpty ? 'Steps' : 'Steps, $done of ${steps.length} done'),
        CardGroup(
          children: [
            for (final step in steps)
              ListTile(
                key: ValueKey(step.id),
                contentPadding: EdgeInsets.zero,
                leading: Checkbox(
                  shape: const CircleBorder(),
                  semanticLabel: 'Done: ${step.title}',
                  value: step.isDone,
                  onChanged: (_) =>
                      toggleDone(context, ref, step, isDone: step.isDone),
                ),
                title: Text(
                  step.title,
                  style: step.isDone
                      ? TextStyle(
                          color: colors.onSurfaceVariant,
                          decoration: TextDecoration.lineThrough)
                      : null,
                ),
                trailing: IconButton(
                  tooltip: 'Delete ${step.title}',
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => deleteItem(context, ref, step),
                ),
                onTap: () => _rename(step),
              ),
            Padding(
              padding: const EdgeInsets.only(left: Gaps.l),
              child: TextField(
                controller: _controller,
                focusNode: _focus,
                textCapitalization: TextCapitalization.sentences,
                textInputAction: TextInputAction.done,
                decoration: InputDecoration(
                  hintText: 'Add a step',
                  filled: false,
                  contentPadding: const EdgeInsets.symmetric(vertical: 14),
                  enabledBorder: InputBorder.none,
                  focusedBorder: InputBorder.none,
                  suffixIcon: IconButton(
                    tooltip: 'Add step',
                    icon: const Icon(Icons.add),
                    onPressed: _add,
                  ),
                ),
                onSubmitted: (_) => _add(),
              ),
            ),
          ],
        ),
      ],
    );
  }
}

/// Files that were shared into AURA.
class _Attachments extends ConsumerWidget {
  const _Attachments({required this.itemId});

  final String itemId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final files =
        ref.watch(_attachmentsProvider(itemId)).valueOrNull ?? const [];
    if (files.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Files'),
        CardGroup(children: [
          for (final file in files)
            ListTile(
              leading: Icon(fileIcon(file.mimeType)),
              title: Text(file.displayName,
                  maxLines: 2, overflow: TextOverflow.ellipsis),
              trailing: const Icon(Icons.open_in_new, size: 20),
              onTap: () async {
                final shown = await attempt(context,
                    () => FilesChannel.view(file.fileName, file.mimeType));
                if (shown == false && context.mounted) {
                  showDone(context, 'No app on this phone can open this file.');
                }
              },
            ),
        ]),
      ],
    );
  }
}

IconData fileIcon(String mimeType) => switch (mimeType.split('/').first) {
      'image' => Icons.image_outlined,
      'video' => Icons.movie_outlined,
      'audio' => Icons.audiotrack_outlined,
      _ => mimeType == 'application/pdf'
          ? Icons.picture_as_pdf_outlined
          : Icons.insert_drive_file_outlined,
    };
