import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/platform/sound_channel.dart';
import '../../../core/providers.dart';
import '../../../core/settings/app_settings.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/time/clock.dart';
import '../../../core/widgets/choice_sheet.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../workspaces/presentation/workspace_picker.dart';
import '../domain/item_draft.dart';
import '../domain/item_service.dart';
import '../domain/item_time.dart';
import 'form_sheets.dart';
import 'item_look.dart';

/// All fields of an item. New items, saved items, captures and shared content
/// are all edited with this one form.
class ItemForm extends ConsumerStatefulWidget {
  const ItemForm({
    super.key,
    required this.draft,
    required this.onChanged,
    this.canChangeType = true,
    this.autofocus = false,
    this.needsReminder = true,
  });

  final ItemDraft draft;
  final ValueChanged<ItemDraft> onChanged;
  final bool canChangeType;
  final bool autofocus;

  /// Off for what is done, or reminds in a moment because it was snoozed.
  final bool needsReminder;

  @override
  ConsumerState<ItemForm> createState() => _ItemFormState();
}

class _ItemFormState extends ConsumerState<ItemForm> {
  late final _title = TextEditingController(text: widget.draft.title);
  late final _notes = TextEditingController(text: widget.draft.notes);
  late final _place = TextEditingController(text: widget.draft.place);

  ItemDraft get _draft => widget.draft;

  /// A place that came with a task, for example from the AI. The field stays
  /// when it is emptied, or it would go while the user types.
  late bool _hasPlace = _draft.place?.isNotEmpty ?? false;

  @override
  void didUpdateWidget(ItemForm old) {
    super.didUpdateWidget(old);
    if (_draft.place?.isNotEmpty ?? false) _hasPlace = true;
    // Changed from outside, for example by Undo.
    for (final (controller, before, after) in [
      (_title, old.draft.title, _draft.title),
      (_notes, old.draft.notes ?? '', _draft.notes ?? ''),
      (_place, old.draft.place ?? '', _draft.place ?? ''),
    ]) {
      if (before != after && controller.text.trim() != after.trim()) {
        controller.text = after;
      }
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _notes.dispose();
    _place.dispose();
    super.dispose();
  }

  void _set(ItemDraft draft) {
    if (!mounted) return;
    final isMoved = draft.time != _draft.time ||
        draft.type != _draft.type ||
        draft.recurrence != _draft.recurrence;
    widget
        .onChanged(isMoved ? draft.ringingAfter(ref.read(nowProvider)) : draft);
  }

  // ── Changes ───────────────────────────────────────────────────────────────

  /// A note has no time. This is what it had before it became one.
  ItemDraft? _timed;

  Future<void> _setType(ItemType type) async {
    var draft = _draft.copyWith(type: type);
    if (type == ItemType.note) {
      _timed = _draft;
      return _set(draft.copyWith(clearTime: true));
    }
    if (_timed case final timed? when _draft.type == ItemType.note) {
      draft = draft.copyWith(
          time: timed.time,
          end: timed.end,
          allDay: timed.allDay,
          recurrence: timed.recurrence,
          reminders: timed.reminders);
    }
    if (type != ItemType.alarm || (draft.time != null && !draft.allDay)) {
      return _set(draft);
    }
    // An alarm without a time could not be saved.
    final timed = await _askTime(draft);
    if (timed != null) _set(timed);
  }

  Future<void> _pickDate() async {
    final now = ref.read(nowProvider);
    final current = _draft.time;
    final first = current != null && current.isBefore(now) ? current : now;
    final last = DateTime(now.year + 20, 12, 31);
    final day = await showDatePicker(
      context: context,
      initialDate: current ?? now,
      firstDate: dayOf(first),
      lastDate: current != null && current.isAfter(last) ? current : last,
    );
    if (day == null) return;
    final time = current ?? endOfDay(day);
    final draft = _draft.movedTo(
      DateTime(day.year, day.month, day.day, time.hour, time.minute),
      allDay: current == null || _draft.allDay,
    );
    _set(draft.copyWith(recurrence: draft.recurrence?.moved(current, day)));
  }

  Future<void> _pickTime() async {
    final draft = await _askTime(_draft);
    if (draft != null) _set(draft);
  }

  /// [draft] at the time that the user chooses, or null if they choose none.
  Future<ItemDraft?> _askTime(ItemDraft draft) async {
    final now = ref.read(nowProvider);
    final current = draft.allDay ? null : draft.time;
    final picked = await showTimePicker(
      context: context,
      initialTime: current == null
          ? TimeOfDay(hour: (now.hour + 1) % 24, minute: 0)
          : TimeOfDay.fromDateTime(current),
    );
    if (picked == null || !mounted) return null;
    return draft.at(
        hour: picked.hour, minute: picked.minute, now: ref.read(nowProvider));
  }

  Future<void> _pickEnd() async {
    final start = _draft.time!;
    final before = _draft.end;
    final picked = await showTimePicker(
      context: context,
      initialTime:
          TimeOfDay.fromDateTime(before ?? start.add(const Duration(hours: 1))),
      helpText: 'Ends at',
    );
    if (picked == null) return;
    // One that goes on for days keeps its last day.
    final day =
        before != null && before.difference(start) > const Duration(days: 1)
            ? before
            : start;
    var end =
        DateTime(day.year, day.month, day.day, picked.hour, picked.minute);
    if (!end.isAfter(start)) end = end.add(const Duration(days: 1));
    _set(_draft.copyWith(end: end));
  }

  Future<void> _pickRepeat() async {
    var draft = _draft;
    if (draft.type == ItemType.alarm && draft.time == null) {
      final timed = await _askTime(draft);
      if (timed == null) return;
      _set(draft = timed);
      if (!mounted) return;
    }
    final now = ref.read(nowProvider);
    final choice = await showRepeatSheet(context,
        current: draft.recurrence, day: draft.time ?? now);
    if (choice == null) return;
    final rule = choice.recurrence;
    if (rule == draft.recurrence) return;
    if (rule == null) return _set(draft.copyWith(clearRecurrence: true));
    final time = draft.time ?? endOfDay(now);
    _set(draft
        .movedTo(rule.firstFrom(dayOf(time), time: time),
            allDay: draft.time == null || draft.allDay)
        .copyWith(recurrence: rule));
  }

  Future<void> _pickReminders() async {
    final choice = await showReminderSheet(
      context,
      current: _reminders,
      allDay: _draft.allDay,
    );
    if (choice != null) _set(_draft.copyWith(reminders: choice));
  }

  Set<int> get _reminders =>
      _draft.reminders ?? {ref.read(settingsProvider).defaultReminder};

  Future<void> _pickWorkspace() async {
    final choice = await showWorkspacePicker(context, _draft.workspaceId);
    if (choice == null) return;
    _set(_draft.copyWith(
        workspaceId: choice.id, clearWorkspace: choice.id == null));
  }

  Future<void> _pickPriority() async {
    final choice = await chooseOne(context,
        title: 'Priority',
        options: {for (final p in ItemPriority.values) p: p.label},
        current: _draft.priority);
    if (choice != null) _set(_draft.copyWith(priority: choice));
  }

  Future<void> _pickSound() async {
    try {
      final choice = await SoundChannel.pick(_draft.soundUri);
      if (choice == null || !mounted) return;
      _set(_draft.copyWith(
          soundUri: choice.sound, clearSound: choice.sound == null));
    } on PlatformException catch (e) {
      if (!mounted) return;
      await tell(
          context,
          e.code == 'unreadable'
              ? 'AURA may not play that sound. Choose another one.'
              : 'The list of sounds could not be opened.');
    }
  }

  // ── Layout ────────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final type = _draft.type;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.canChangeType) ...[
          SegmentedButton<ItemType>(
            showSelectedIcon: false,
            segments: [
              for (final t in ItemType.values)
                ButtonSegment(
                  value: t,
                  // Large text would cut the words off.
                  label: FittedBox(
                      fit: BoxFit.scaleDown, child: Text(t.label, maxLines: 1)),
                ),
            ],
            selected: {type},
            onSelectionChanged: (s) => _setType(s.single),
          ),
          const SizedBox(height: Gaps.l),
        ],
        Named(
          'Title',
          child: TextField(
            controller: _title,
            autofocus: widget.autofocus,
            textCapitalization: TextCapitalization.sentences,
            textInputAction: TextInputAction.done,
            minLines: 1,
            maxLines: 4,
            style: theme.textTheme.titleMedium,
            decoration: InputDecoration(
              hintText: switch (type) {
                ItemType.task => 'What needs to be done?',
                ItemType.event => 'What is happening?',
                ItemType.alarm => 'Name of the alarm',
                ItemType.note => 'Title',
              },
            ),
            onChanged: (text) => _set(_draft.copyWith(title: text)),
          ),
        ),
        const SizedBox(height: Gaps.m),
        if (type == ItemType.note) ...[
          _notesField('Write something', minLines: 8),
          const SizedBox(height: Gaps.m),
          CardGroup(children: [_workspaceRow()]),
        ] else ...[
          CardGroup(children: [
            if (type == ItemType.alarm) ..._alarmRows() else ..._timeRows(),
            if (_draft.time != null || type == ItemType.alarm) _repeatRow(),
            if (_draft.time != null && type != ItemType.alarm) _reminderRow(),
            if (type == ItemType.alarm) _soundRow(),
          ]),
          const SizedBox(height: Gaps.m),
          if (type != ItemType.alarm) ...[
            CardGroup(children: [
              _workspaceRow(),
              if (type == ItemType.task) _priorityRow(),
            ]),
            const SizedBox(height: Gaps.m),
            if (type == ItemType.event || _hasPlace) ...[
              Named(
                'Place',
                child: TextField(
                  controller: _place,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    hintText: 'Place',
                    prefixIcon: Icon(Icons.place_outlined),
                  ),
                  onChanged: (text) => _set(_draft.copyWith(place: text)),
                ),
              ),
              const SizedBox(height: Gaps.m),
            ],
          ],
          _notesField('Notes', minLines: 2),
        ],
      ],
    );
  }

  Widget _notesField(String hint, {required int minLines}) => Named(
        'Notes',
        child: TextField(
          controller: _notes,
          textCapitalization: TextCapitalization.sentences,
          keyboardType: TextInputType.multiline,
          minLines: minLines,
          maxLines: null,
          decoration: InputDecoration(hintText: hint),
          onChanged: (text) => _set(_draft.copyWith(notes: text)),
        ),
      );

  List<Widget> _timeRows() {
    final time = _draft.time;
    final text = context.timeText;
    final now = ref.watch(nowProvider);
    return [
      FormRow(
        icon: Icons.calendar_today_outlined,
        label: 'Date',
        value: time == null ? null : text.day(time, now: now),
        onTap: _pickDate,
        onClear:
            time == null ? null : () => _set(_draft.copyWith(clearTime: true)),
      ),
      FormRow(
        icon: Icons.schedule,
        label: _draft.type == ItemType.event ? 'Starts' : 'Time',
        value: time == null || _draft.allDay ? null : text.time(time),
        empty: time == null ? 'None' : 'Any time',
        onTap: _pickTime,
        onClear: time == null || _draft.allDay
            ? null
            : () => _set(_draft.movedTo(endOfDay(time), allDay: true)),
      ),
      if (_draft.type == ItemType.event && time != null && !_draft.allDay)
        FormRow(
          icon: Icons.schedule_outlined,
          label: 'Ends',
          value: switch (_draft.end) {
            null => null,
            final end when dayOf(end) == dayOf(time) => text.time(end),
            final end => text.dayAndTime(end, now: now),
          },
          onTap: _pickEnd,
          onClear: _draft.end == null
              ? null
              : () => _set(_draft.copyWith(clearEnd: true)),
        ),
    ];
  }

  List<Widget> _alarmRows() {
    final time = _draft.time;
    final theme = Theme.of(context);
    return [
      InkWell(
        onTap: _pickTime,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Gaps.l),
          child: Column(
            children: [
              Text(
                time == null ? '--:--' : context.timeText.time(time),
                style: theme.textTheme.displaySmall?.copyWith(fontSize: 48),
              ),
              Text(
                time == null ? 'Tap to choose the time' : 'Tap to change',
                style: theme.textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
      if (time != null && _draft.recurrence == null)
        FormRow(
          icon: Icons.calendar_today_outlined,
          label: 'Date',
          value: context.timeText.day(time, now: ref.watch(nowProvider)),
          onTap: _pickDate,
        ),
    ];
  }

  Widget _repeatRow() => FormRow(
        icon: Icons.repeat,
        label: 'Repeat',
        value: _draft.recurrence?.label,
        empty: 'Never',
        onTap: _pickRepeat,
        onClear: _draft.recurrence == null
            ? null
            : () => _set(_draft.copyWith(clearRecurrence: true)),
      );

  Widget _reminderRow() {
    final minutes = _reminders.toList()..sort();
    return FormRow(
      icon: minutes.isEmpty
          ? Icons.notifications_off_outlined
          : Icons.notifications_outlined,
      label: 'Remind',
      value: minutes.isEmpty
          ? null
          : minutes
              .map((m) =>
                  _draft.allDay ? allDayReminderLabel(m) : reminderLabel(m))
              .toSet()
              .join(', '),
      empty: 'Never',
      note: widget.needsReminder
          ? noReminderText(_draft,
              now: ref.watch(nowProvider), text: context.timeText)
          : null,
      onTap: _pickReminders,
    );
  }

  Widget _workspaceRow() {
    final workspace = ref.watch(workspaceByIdProvider(_draft.workspaceId));
    return FormRow(
      icon: Icons.folder_outlined,
      label: 'Workspace',
      value: workspace == null
          ? null
          : workspace.isArchived
              ? '${workspace.name} (archived)'
              : workspace.name,
      onTap: _pickWorkspace,
    );
  }

  Widget _priorityRow() => FormRow(
        icon: Icons.flag_outlined,
        label: 'Priority',
        value: _draft.priority.label,
        onTap: _pickPriority,
      );

  Widget _soundRow() => FutureBuilder(
        future: _draft.soundUri == ''
            ? Future.value('Silent')
            : SoundChannel.title(_draft.soundUri),
        builder: (context, title) => FormRow(
          icon: Icons.music_note_outlined,
          label: 'Sound',
          value: title.data,
          empty: 'Default',
          onTap: _pickSound,
        ),
      );
}

/// One choice in a form: what it is, what is chosen, and a way to clear it.
class FormRow extends StatelessWidget {
  const FormRow({
    super.key,
    required this.icon,
    required this.label,
    required this.value,
    this.empty = 'None',
    this.note,
    required this.onTap,
    this.onClear,
  });

  final IconData icon;
  final String label;
  final String? value;
  final String empty;

  /// What the user should know about the choice.
  final String? note;
  final VoidCallback onTap;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListTile(
      leading: Icon(icon, size: 22),
      title: SpreadLine(
        start: Text(label, style: theme.textTheme.bodyMedium),
        end: Text(
          value ?? empty,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: value == null ? null : FontWeight.w600,
            color: value == null ? theme.colorScheme.onSurfaceVariant : null,
          ),
        ),
      ),
      subtitle: note == null
          ? null
          : Text(note!,
              style: TextStyle(color: StatusColors.of(context).warning)),
      trailing: onClear == null
          ? null
          : IconButton(
              tooltip: 'Remove ${label.toLowerCase()}',
              icon: const Icon(Icons.close, size: 20),
              onPressed: onClear,
            ),
      contentPadding:
          EdgeInsets.only(left: Gaps.l, right: onClear == null ? Gaps.l : 0),
      onTap: onTap,
    );
  }
}
