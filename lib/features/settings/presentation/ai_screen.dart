import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../core/config/ai_providers.dart';
import '../../../core/config/ai_settings.dart';
import '../../../core/navigation/leave_guard.dart';
import '../../../core/security/secret_store.dart';
import '../../../core/theme/app_theme.dart';
import '../../../core/widgets/choice_sheet.dart';
import '../../../core/widgets/feedback.dart';
import '../../../core/widgets/layout.dart';
import '../../capture/data/ai_client.dart';
import '../../capture/domain/capture_consent.dart';
import '../../capture/presentation/capture_controller.dart';

final secretStoreProvider = Provider((ref) => const SecretStore());

/// Chooses the AI service, the model and the key.
class AiScreen extends ConsumerStatefulWidget {
  const AiScreen({super.key});

  @override
  ConsumerState<AiScreen> createState() => _AiScreenState();
}

class _AiScreenState extends ConsumerState<AiScreen> {
  static const _custom = 'custom';

  final _address = TextEditingController();
  final _model = TextEditingController();
  final _key = TextEditingController();
  String? _providerId;
  bool _showKey = false;
  bool _isBusy = false;
  final _resultKey = GlobalKey();

  /// What the fields held when they were loaded or saved.
  ({String? id, String address, String model, String key})? _saved;

  /// The key as it is stored for the current address.
  String _storedKey = '';

  /// What the fields of a service held when the user chose another one, in case
  /// they come back.
  final _left = <String, ({String address, String model, String key})>{};

  /// What the last check found.
  ({bool worked, String text})? _result;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _address.dispose();
    _model.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final settings = await AiSettings.load(ref.read(secretStoreProvider));
    if (!mounted) return;
    setState(() {
      _providerId = AiProvider.byId(settings.providerId)?.id ?? _custom;
      _address.text = settings.baseUrl;
      _model.text = settings.model;
      _key.text = _storedKey = settings.apiKey;
      _saved = _fields;
    });
  }

  AiProvider? get _provider => AiProvider.byId(_providerId ?? '');

  /// Only these have an address that the user has to know.
  bool get _hasOwnAddress =>
      _provider == null || AiProvider.isLocalAddress(_provider!.baseUrl);

  ({String? id, String address, String model, String key}) get _fields => (
        id: _providerId,
        address: _address.text,
        model: _model.text,
        key: _key.text,
      );

  void _changed() => setState(() => _result = null);

  void _show(({bool worked, String text}) result) {
    setState(() => _result = result);
    // It appears below the button, which can be the last thing in sight.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final place = _resultKey.currentContext;
      if (place != null && place.mounted) {
        Scrollable.ensureVisible(place,
            alignmentPolicy: ScrollPositionAlignmentPolicy.keepVisibleAtEnd,
            duration: const Duration(milliseconds: 200));
      }
    });
  }

  Future<void> _chooseProvider() async {
    final id = await chooseOne(
      context,
      title: 'AI service',
      current: _providerId,
      options: {
        for (final p in AiProvider.all) p.id: p.label,
        _custom: 'Another service',
      },
    );
    if (id == null || id == _providerId) return;
    final provider = AiProvider.byId(id);
    final before = _left[id];
    final address = before?.address ?? provider?.baseUrl ?? '';
    final key = await _keyOf(address);
    if (!mounted) return;
    _left[_providerId!] =
        (address: _address.text, model: _model.text, key: _key.text);
    _providerId = id;
    _address.text = address;
    _model.text = before?.model ?? provider?.defaultModel ?? '';
    _storedKey = key;
    _key.text = before?.key ?? key;
    _changed();
  }

  /// The key belongs to a server, so another server means another key.
  Future<String> _keyOf(String address) async => address.trim().isEmpty
      ? ''
      : await ref.read(secretStoreProvider).readApiKey(address);

  Future<void> _addressChanged() async {
    _changed();
    // A key that was typed just now is meant for this address.
    if (_key.text != _storedKey) return;
    final address = _address.text;
    final key = await _keyOf(address);
    if (!mounted || _address.text != address || _key.text != _storedKey) {
      return;
    }
    setState(() => _key.text = _storedKey = key);
  }

  Future<void> _chooseModel() async {
    final model = await chooseOne(
      context,
      title: 'Model',
      current: _model.text,
      options: {for (final m in _provider!.models) m: m},
    );
    if (model == null) return;
    _model.text = model;
    _changed();
  }

  AiSettings get _settings => AiSettings(
        providerId: _providerId ?? _custom,
        baseUrl: AiProvider.normalizeBaseUrl(_address.text),
        model: _model.text.trim(),
        apiKey: _key.text.trim(),
      );

  Future<bool> _save() async {
    final settings = _settings;
    final problem = settings.addressProblem ??
        (settings.model.isEmpty ? 'Enter the name of the model.' : null);
    if (problem != null) {
      _show((worked: false, text: problem));
      return false;
    }
    try {
      await ref
          .read(secretStoreProvider)
          .writeApiKey(settings.baseUrl, settings.apiKey);
      await AiSettings.save(
          providerId: settings.providerId,
          baseUrl: settings.baseUrl,
          model: settings.model);
    } on SecretStoreException catch (e) {
      if (mounted) _show((worked: false, text: '$e'));
      return false;
    }
    _storedKey = settings.apiKey;
    if (mounted) setState(() => _saved = _fields);
    return true;
  }

  /// Saves, and asks the service a harmless question.
  Future<void> _saveAndTest() async {
    FocusScope.of(context).unfocus();
    setState(() {
      _isBusy = true;
      _result = null;
    });
    if (await _save()) {
      final settings = _settings;
      ({bool worked, String text}) result;
      if (!settings.canCall) {
        result = (
          worked: true,
          text: 'Saved. Without a key, AURA reads what you say on the phone.'
        );
      } else {
        try {
          await ref.read(captureReaderProvider).test(settings);
          result = await CaptureConsent.isGiven()
              ? (worked: true, text: 'It works. AURA uses it from now on.')
              : (
                  worked: true,
                  text: 'It works. AURA uses it once you allow “Process my '
                      'words” in Settings.'
                );
        } on AiException catch (e) {
          result = (worked: false, text: 'Saved, but it does not work yet. $e');
        }
      }
      if (mounted) _show(result);
    }
    if (mounted) setState(() => _isBusy = false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final status = StatusColors.of(context);
    final provider = _provider;
    final keyUrl = provider?.keyUrl;
    final isLocal = AiProvider.isLocalAddress(_address.text);
    return LeaveGuard(
      isUnsaved: _saved != null && _fields != _saved,
      onLeave: () => confirm(context,
          title: 'Discard your changes?',
          text: 'The AI settings have not been saved.',
          action: 'Discard',
          cancel: 'Keep editing'),
      child: Scaffold(
        appBar: AppBar(title: const Text('AI service')),
        body: _providerId == null
            ? null
            : PageList(children: [
                Padding(
                  padding: const EdgeInsets.symmetric(
                      horizontal: Gaps.xs, vertical: Gaps.s),
                  child: Text(
                    'AURA can read simple sentences by itself. With an AI '
                    'service it also understands complicated ones, and other '
                    'languages. You need a key of your own.',
                    style: theme.textTheme.bodySmall,
                  ),
                ),
                const SizedBox(height: Gaps.s),
                CardGroup(children: [
                  ListTile(
                    title: const Text('Service'),
                    subtitle: Text(provider?.label ?? 'Another service'),
                    trailing: const Icon(Icons.expand_more),
                    onTap: _chooseProvider,
                  ),
                ]),
                if (provider?.notice case final notice?) ...[
                  const SizedBox(height: Gaps.m),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.info_outline,
                          size: 20, color: theme.colorScheme.onSurfaceVariant),
                      const SizedBox(width: Gaps.s),
                      Expanded(
                          child:
                              Text(notice, style: theme.textTheme.bodySmall)),
                    ],
                  ),
                ],
                if (_hasOwnAddress) ...[
                  const SectionTitle('Address'),
                  Named(
                    'Address',
                    child: TextField(
                      controller: _address,
                      keyboardType: TextInputType.url,
                      autocorrect: false,
                      decoration: const InputDecoration(
                          hintText: 'https://example.com/v1'),
                      onChanged: (_) => _addressChanged(),
                    ),
                  ),
                ],
                const SectionTitle('Model'),
                Named(
                  'Model',
                  child: TextField(
                    controller: _model,
                    autocorrect: false,
                    decoration: InputDecoration(
                      hintText: 'Name of the model',
                      suffixIcon: provider == null
                          ? null
                          : IconButton(
                              tooltip: 'Suggested models',
                              icon: const Icon(Icons.expand_more),
                              onPressed: _chooseModel,
                            ),
                    ),
                    onChanged: (_) => _changed(),
                  ),
                ),
                SectionTitle(isLocal ? 'API key, if it needs one' : 'API key'),
                Named(
                  'API key',
                  child: TextField(
                    controller: _key,
                    obscureText: !_showKey,
                    autocorrect: false,
                    enableSuggestions: false,
                    decoration: InputDecoration(
                      hintText: 'Paste your key',
                      suffixIcon: IconButton(
                        tooltip: _showKey ? 'Hide the key' : 'Show the key',
                        icon: Icon(_showKey
                            ? Icons.visibility_off_outlined
                            : Icons.visibility_outlined),
                        onPressed: () => setState(() => _showKey = !_showKey),
                      ),
                    ),
                    onChanged: (_) => _changed(),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(Gaps.xs),
                  child: Text(
                      'It is encrypted on this phone and only sent to this '
                      'service.',
                      style: theme.textTheme.bodySmall),
                ),
                if (keyUrl != null)
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => attempt(
                          context,
                          () => launchUrl(Uri.parse(keyUrl),
                              mode: LaunchMode.externalApplication)),
                      icon: const Icon(Icons.open_in_new, size: 18),
                      label: const Text('Get a key'),
                    ),
                  ),
                const SizedBox(height: Gaps.l),
                FilledButton(
                  onPressed: _isBusy ? null : _saveAndTest,
                  child: Text(_isBusy ? 'Checking…' : 'Save and test'),
                ),
                if (_result case final result?) ...[
                  const SizedBox(height: Gaps.m),
                  Semantics(
                    key: _resultKey,
                    liveRegion: true,
                    child: Text(
                      result.text,
                      style: theme.textTheme.bodyMedium?.copyWith(
                          color: result.worked
                              ? status.success
                              : theme.colorScheme.error),
                    ),
                  ),
                ],
              ]),
      ),
    );
  }
}
