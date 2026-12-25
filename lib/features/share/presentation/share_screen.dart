import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/log.dart';
import '../../../core/providers.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../capture/data/ai_client.dart';
import '../../capture/data/capture_reader.dart';
import '../../capture/domain/capture_action.dart';
import '../../capture/presentation/capture_controller.dart';
import '../../items/data/attachment_store.dart';
import '../../items/domain/item_draft.dart';
import '../../items/domain/item_time.dart';
import '../../items/presentation/item_form.dart';
import '../../items/presentation/item_look.dart';
import '../../items/presentation/item_screen.dart' show fileIcon;
import '../../reminders/presentation/notification_question.dart';
import '../data/image_text.dart';
import '../data/page_title.dart';
import '../data/share_channel.dart';

final shareChannelProvider = Provider((ref) => const ShareChannel());
final imageTextProvider = Provider((ref) => const ImageText());
final pageTitleProvider = Provider((ref) => const PageTitle());

/// Keeps what another app shared as a note, or anything else the user makes
/// of it. Nothing is saved before the user says so.
class ShareScreen extends ConsumerStatefulWidget {
  const ShareScreen({super.key});

  @override
  ConsumerState<ShareScreen> createState() => _ShareScreenState();
}

class _ShareScreenState extends ConsumerState<ShareScreen> {
  SharedContent? _content;
  ItemDraft _draft = const ItemDraft(type: ItemType.note, title: '');
  bool _titleTouched = false;
  bool _isTouched = false;

  /// The AI has changed the fields, and the user nothing since.
  bool _wasFilledIn = false;
  bool _usesAi = false;
  bool _isBusy = false;

  /// It cannot be discarded any more.
  bool _isSaving = false;

  /// The text of a picture or the title of a page is still on its way.
  bool _isReading = false;

  /// Ends when the pictures have been read.
  Future<void> _pictures = Future.value();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    var content = const SharedContent();
    try {
      content = await ref.read(shareChannelProvider).content();
    } catch (_) {
      // Shown as empty below.
    }
    final usesAi = await CaptureReader.usesAi();
    if (!mounted) return;
    final text = content.text.trim();
    final link = PageTitle.linkIn(text);
    setState(() {
      _content = content;
      _usesAi = usesAi;
      _isReading = true;
      _draft = ItemDraft(
        type: ItemType.note,
        title: _firstTitle(content, link),
        notes: text,
      );
    });
    _pictures = _readPictures(content);
    if (link != null && content.subject.isEmpty && _isOnlyLink(text, link)) {
      _suggestTitle(await ref.read(pageTitleProvider).of(link));
    }
    await _pictures;
    if (mounted) setState(() => _isReading = false);
  }

  Future<void> _readPictures(SharedContent content) async {
    for (final file in content.files) {
      if (!file.mimeType.startsWith('image/')) continue;
      final words = await ref.read(imageTextProvider).read(file.path);
      if (!mounted) return;
      if (words.isEmpty) continue;
      final notes = _draft.notes ?? '';
      setState(() => _draft =
          _draft.copyWith(notes: notes.isEmpty ? words : '$notes\n\n$words'));
      _suggestTitle(_short(words));
    }
  }

  bool _isOnlyLink(String text, Uri link) => !text.contains(RegExp(r'\s'));

  String _firstTitle(SharedContent content, Uri? link) {
    if (content.subject.trim().isNotEmpty) return content.subject.trim();
    final text = content.text.trim();
    if (link != null && _isOnlyLink(text, link)) return link.host;
    if (text.isNotEmpty) return _short(text);
    return content.files.firstOrNull?.name ?? '';
  }

  String _short(String text) {
    final line = text.split('\n').first.trim();
    final letters = line.characters;
    return letters.length <= 80
        ? line
        : '${letters.take(77).toString().trim()}…';
  }

  /// Better than a file name or an address, but not than what the user typed.
  void _suggestTitle(String? title) {
    if (title == null || title.isEmpty || _titleTouched || !mounted) return;
    setState(() => _draft = _draft.copyWith(title: title));
  }

  void _change(ItemDraft draft) {
    // "Undo" would take this change away as well.
    if (_wasFilledIn) ScaffoldMessenger.of(context).hideCurrentSnackBar();
    setState(() {
      if (draft.title != _draft.title) _titleTouched = true;
      _isTouched = true;
      _wasFilledIn = false;
      _draft = draft;
    });
  }

  Future<void> _fillIn() async {
    // The answer would overwrite what is typed while it is on its way.
    FocusScope.of(context).unfocus();
    setState(() => _isBusy = true);
    await _pictures;
    if (!mounted) return;
    final before = _draft;
    final text = '${_draft.title}\n${_draft.notes ?? ''}'.trim();
    String? problem;
    try {
      final workspaces = await ref.read(databaseProvider).workspaceDao.getAll();
      final understood = await ref.read(captureReaderProvider).read(text,
          spokenAt: DateTime.now(),
          workspaces: [for (final w in workspaces) w.name]);
      if (understood.action
          case CreateItem(:final draft, :final workspaceName)) {
        final workspace = workspaceName == null
            ? null
            : await ref.read(workspaceServiceProvider).find(workspaceName);
        if (!mounted) return;
        // What the user chose stays, unless the AI found something better.
        final hasTime = draft.time != null || draft.type == ItemType.note;
        _draft = draft.copyWith(
          notes: before.notes,
          workspaceId: workspace?.id ?? before.workspaceId,
          time: hasTime ? null : before.time,
          allDay: hasTime ? null : before.allDay,
          recurrence: hasTime ? null : before.recurrence,
          place: draft.place ?? before.place,
          priority:
              before.priority == ItemPriority.medium ? null : before.priority,
          reminders: draft.reminders ?? before.reminders,
        );
        _titleTouched = _isTouched = _wasFilledIn = true;
        showDone(context, 'Filled in. Please check it.', undo: () async {
          if (mounted) setState(() => _draft = before);
        });
      } else {
        problem = 'The AI found nothing to plan in it.';
      }
    } on AiException catch (e) {
      problem = e.message;
    } catch (e) {
      logFailure('Filling in failed', e);
      problem = 'That did not work. Please try again.';
    }
    if (!mounted) return;
    setState(() => _isBusy = false);
    if (problem != null) showDone(context, problem);
  }

  Future<void> _save() async {
    if (_isBusy) return;
    setState(() => _isBusy = _isSaving = true);
    await _pictures;
    if (!mounted) return;
    if (_draft.missing case final missing?) {
      setState(() => _isBusy = _isSaving = false);
      return showDone(context, missing);
    }
    final files = AttachmentStore(ref.read(databaseProvider));
    final service = ref.read(itemServiceProvider);
    final item = await attempt(context, () async {
      final item = await service.create(_draft.named);
      try {
        for (final file in _content?.files ?? const <SharedFile>[]) {
          await files.add(item.id, file);
        }
      } catch (_) {
        // All or nothing, so that a second try does not save it twice.
        await service.undoCreate(item.id);
        rethrow;
      }
      return item;
    });
    if (!mounted) return;
    if (item == null) return setState(() => _isBusy = _isSaving = false);
    await askForReminders(context, item);
    await ref.read(shareChannelProvider).close();
  }

  Future<void> _close() async {
    if (_isSaving) return;
    if (_isTouched &&
        !await confirm(context,
            title: _draft.discardQuestion,
            text: 'It has not been saved yet.',
            action: 'Discard',
            cancel: 'Keep editing')) {
      return;
    }
    await ref.read(shareChannelProvider).close();
  }

  @override
  Widget build(BuildContext context) => PopScope(
        canPop: !_isTouched && !_isSaving,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _close();
        },
        child: _page(context),
      );

  Widget _page(BuildContext context) {
    final content = _content;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
            tooltip: 'Discard',
            icon: const Icon(Icons.close),
            onPressed: _close),
        title: const Text('Save to AURA'),
        actions: [
          if (content != null && !content.isEmpty)
            Padding(
              padding: const EdgeInsets.only(right: Gaps.s),
              child: TextButton(
                  onPressed: _isBusy ? null : _save, child: const Text('Save')),
            ),
        ],
        bottom: _isBusy || _isReading || content == null
            ? const PreferredSize(
                preferredSize: Size.fromHeight(4),
                child: LinearProgressIndicator())
            : null,
      ),
      body: content == null
          ? null
          : content.isEmpty
              ? Notice(
                  icon: Icons.error_outline,
                  title: 'This could not be read',
                  text: content.skipped > 0
                      ? 'AURA can keep up to 10 files of 50 MB each.'
                      : 'The other app did not hand anything over.',
                  action: OutlinedButton(
                      onPressed: _close, child: const Text('Close')),
                )
              : PageList(children: [
                  const SizedBox(height: Gaps.s),
                  if (content.skipped > 0)
                    Padding(
                      padding: const EdgeInsets.only(bottom: Gaps.m),
                      child: Text(
                        content.skipped == 1
                            ? 'One file is not included. AURA can keep up to '
                                '10 files of 50 MB each.'
                            : '${content.skipped} files are not included. AURA '
                                'can keep up to 10 files of 50 MB each.',
                        style:
                            TextStyle(color: StatusColors.of(context).warning),
                      ),
                    ),
                  if (content.files.isNotEmpty) ...[
                    CardGroup(children: [
                      for (final file in content.files)
                        ListTile(
                          leading: Icon(fileIcon(file.mimeType)),
                          title: Text(file.name,
                              maxLines: 1, overflow: TextOverflow.ellipsis),
                        ),
                    ]),
                    const SizedBox(height: Gaps.m),
                  ],
                  ExcludeFocus(
                    excluding: _isBusy,
                    child: AbsorbPointer(
                      absorbing: _isBusy,
                      child: ItemForm(draft: _draft, onChanged: _change),
                    ),
                  ),
                  if (_usesAi) ...[
                    const SizedBox(height: Gaps.l),
                    OutlinedButton.icon(
                      onPressed: _isBusy ? null : _fillIn,
                      icon: const Icon(Icons.auto_awesome_outlined),
                      label: const Text('Fill in with AI'),
                    ),
                  ],
                ]),
    );
  }
}
