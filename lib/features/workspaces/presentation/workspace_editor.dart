import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/navigation/leave_guard.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_icons.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../../database/app_database.dart';
import 'workspace_look.dart';

/// Creates a workspace and opens it.
Future<void> addWorkspace(BuildContext context) async {
  final id = await showWorkspaceEditor(context);
  if (id != null && context.mounted) await context.push('/workspace/$id');
}

/// Creates a workspace, or changes [workspace]. Returns its ID.
Future<String?> showWorkspaceEditor(BuildContext context,
        {Workspace? workspace}) =>
    showSheet<String>(
      context,
      holdsWork: true,
      builder: (_) => _WorkspaceEditor(workspace: workspace),
    );

class _WorkspaceEditor extends ConsumerStatefulWidget {
  const _WorkspaceEditor({this.workspace});

  final Workspace? workspace;

  @override
  ConsumerState<_WorkspaceEditor> createState() => _WorkspaceEditorState();
}

class _WorkspaceEditorState extends ConsumerState<_WorkspaceEditor> {
  late final _name = TextEditingController(text: widget.workspace?.name);
  late String _color = widget.workspace?.colorHex ?? workspaceColors.keys.first;
  late IconData _icon = widget.workspace?.icon ?? AppIcons.folder;
  final _nameKey = GlobalKey();
  String? _problem;
  bool _isSaving = false;

  bool get _isChanged {
    final (name, before) = (_name.text.trim(), widget.workspace);
    if (before == null) return name.isNotEmpty;
    return name != before.name ||
        _color != before.colorHex ||
        _icon != before.icon;
  }

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    _isSaving = true;
    final service = ref.read(workspaceServiceProvider);
    final iconKey =
        workspaceIcons.entries.firstWhere((e) => e.value == _icon).key;
    final id = await attempt(context, () async {
      final existing = widget.workspace;
      final namesake = await service.named(_name.text);
      if (namesake != null && namesake.id != existing?.id) {
        if (!mounted) return null;
        setState(() => _problem = namesake.isArchived
            ? 'A workspace with this name is in the archive.'
            : 'You already have a workspace with this name.');
        // On a small phone the field has been scrolled out of sight.
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final field = _nameKey.currentContext;
          if (field != null && field.mounted) {
            Scrollable.ensureVisible(field,
                duration: const Duration(milliseconds: 200));
          }
        });
        return null;
      }
      if (existing == null) {
        final created = await service.create(_name.text,
            colorHex: _color, iconKey: iconKey);
        return created.id;
      }
      await service.edit(existing.id,
          name: _name.text, colorHex: _color, iconKey: iconKey);
      return existing.id;
    });
    _isSaving = false;
    if (id != null && mounted) closePage(context, id);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final color = colorFromHex(_color);
    return LeaveGuard(
      isUnsaved: _isChanged,
      onLeave: () => confirm(context,
          title: widget.workspace == null
              ? 'Discard this workspace?'
              : 'Discard your changes?',
          text: 'It has not been saved yet.',
          action: 'Discard',
          cancel: 'Keep editing'),
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(Gaps.l, 0, Gaps.l,
            Gaps.l + MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                WorkspaceBadge(icon: _icon, color: color),
                const SizedBox(width: Gaps.m),
                Expanded(
                  child: Text(
                      widget.workspace == null
                          ? 'New workspace'
                          : 'Edit workspace',
                      style: theme.textTheme.titleLarge),
                ),
              ],
            ),
            const SizedBox(height: Gaps.l),
            Named(
              'Name',
              key: _nameKey,
              child: TextField(
                controller: _name,
                autofocus: widget.workspace == null,
                maxLength: 40,
                textCapitalization: TextCapitalization.sentences,
                decoration: InputDecoration(
                    hintText: 'Name',
                    counterText: '',
                    errorText: _problem,
                    errorMaxLines: 3),
                onChanged: (_) => setState(() => _problem = null),
              ),
            ),
            const SizedBox(height: Gaps.l),
            Caps('Colour', style: theme.textTheme.labelMedium),
            Wrap(
              children: [
                for (final MapEntry(key: hex, value: name)
                    in workspaceColors.entries)
                  _Choice(
                    label: 'Colour: $name',
                    isSelected: hex == _color,
                    onTap: () => setState(() => _color = hex),
                    // The line keeps pale colours apart from a white sheet.
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: theme.colorScheme.outline),
                      ),
                      child: CircleAvatar(
                          radius: 14, backgroundColor: colorFromHex(hex)),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: Gaps.m),
            Caps('Icon', style: theme.textTheme.labelMedium),
            Wrap(
              children: [
                for (final MapEntry(:key, :value) in workspaceIcons.entries)
                  _Choice(
                    label: 'Icon: $key',
                    isSelected: value == _icon,
                    onTap: () => setState(() => _icon = value),
                    child: Icon(value),
                  ),
              ],
            ),
            const SizedBox(height: Gaps.l),
            FilledButton(
              onPressed: _name.text.trim().isEmpty ? null : _save,
              child: Caps(
                  widget.workspace == null ? 'Create workspace' : 'Save',
                  textAlign: TextAlign.center),
            ),
          ],
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({
    required this.label,
    required this.isSelected,
    required this.onTap,
    required this.child,
  });

  final String label;
  final bool isSelected;
  final VoidCallback onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        selected: isSelected,
        label: label,
        child: InkResponse(
          onTap: onTap,
          radius: 24,
          child: Container(
            width: 48,
            height: 48,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: isSelected
                  ? Border.all(
                      color: Theme.of(context).colorScheme.onSurface, width: 2)
                  : null,
            ),
            child: child,
          ),
        ),
      );
}
