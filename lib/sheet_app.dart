import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/settings/app_settings.dart';
import 'core/theme/app_theme.dart';
import 'core/time/time_text.dart';
import 'core/widgets/feedback.dart';
import 'core/widgets/layout.dart';
import 'features/capture/presentation/capture_controller.dart';
import 'features/capture/presentation/capture_review.dart';
import 'features/capture/presentation/capture_sheet.dart';
import 'features/capture/domain/capture_saver.dart';
import 'core/theme/app_icons.dart';

/// The small app that opens over other apps, without the start-up work of the
/// main app.
class SheetApp extends ConsumerWidget {
  const SheetApp({super.key, required this.home});

  final Widget home;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(settingsProvider);
    return MaterialApp(
      title: 'AURA',
      debugShowCheckedModeBanner: false,
      color: Colors.transparent,
      theme: AppTheme.of(settings.accent, Brightness.light),
      darkTheme: AppTheme.of(settings.accent, Brightness.dark),
      themeMode: settings.themeMode,
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      supportedLocales: appLocales,
      home: home,
    );
  }
}

/// The capture sheet as opened by the floating button, the tile or the app
/// shortcut, through `CaptureActivity.kt`.
class CaptureOverlay extends ConsumerStatefulWidget {
  const CaptureOverlay({super.key});

  @override
  ConsumerState<CaptureOverlay> createState() => _CaptureOverlayState();
}

class _CaptureOverlayState extends ConsumerState<CaptureOverlay> {
  static const _channel = MethodChannel('aura/capture');

  /// A new number starts a new capture.
  int _round = 0;
  Saved? _saved;

  /// Off after closing, until Android opens it again. A sheet that is merely
  /// invisible would go on listening.
  bool _isOpen = true;

  @override
  void initState() {
    super.initState();
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'opened') await _reopen();
    });
  }

  @override
  void dispose() {
    _channel.setMethodCallHandler(null);
    super.dispose();
  }

  /// The engine stays alive between two uses, so begin afresh, but do not
  /// throw away what the user was still working on.
  Future<void> _reopen() async {
    // Settings may have changed in the main app.
    await ref.read(prefsProvider).reload();
    ref.invalidate(settingsProvider);
    if (!mounted) return;
    final state = ref.read(captureProvider);
    final isUnfinished = _isOpen &&
        _saved == null &&
        (state is CaptureReview ||
            state is CaptureReading ||
            state is CaptureListening ||
            (state is CaptureReady &&
                ref.read(captureProvider.notifier).draft.trim().isNotEmpty));
    if (isUnfinished) return;
    Navigator.of(context).popUntil((route) => route.isFirst);
    // Its words must not get into the new one.
    ref.invalidate(captureProvider);
    setState(() {
      _round++;
      _saved = null;
      _isOpen = true;
    });
  }

  bool _isAsking = false;

  /// The user taps beside the sheet or goes back.
  Future<void> _leave() async {
    if (_isAsking) return;
    _isAsking = true;
    final mayClose = _saved != null ||
        !ref.read(isCorrectedProvider) ||
        await mayLoseCorrections(context);
    _isAsking = false;
    if (mayClose && mounted) await _close();
  }

  Future<void> _close() async {
    // Words that are not saved wait on Home.
    final kept = _saved == null
        ? ref.read(captureProvider.notifier).leave()
        : Future.value();
    setState(() {
      _isOpen = false;
      _saved = null;
    });
    ref.invalidate(captureProvider);
    try {
      await kept;
    } finally {
      await _channel.invokeMethod('close');
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isOpen) return const SizedBox.shrink();
    final saved = _saved;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) => _leave(),
      child: Scaffold(
        backgroundColor: Colors.black54,
        resizeToAvoidBottomInset: false,
        body: Column(
          children: [
            Expanded(
              child: Semantics(
                label: 'Close',
                button: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _leave,
                ),
              ),
            ),
            ConstrainedBox(
              constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * .88),
              child: Material(
                color: Theme.of(context).colorScheme.surfaceContainer,
                borderRadius:
                    const BorderRadius.vertical(top: Radius.circular(28)),
                clipBehavior: Clip.antiAlias,
                child: Padding(
                  padding: const EdgeInsets.only(top: Gaps.xl),
                  child: saved == null
                      ? CaptureSheet(
                          key: ValueKey(_round),
                          onSaved: (saved) => setState(() => _saved = saved),
                          onClose: _close,
                        )
                      : _SavedView(saved, onClose: _close),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Says what was saved. The main app does this with a snack bar.
class _SavedView extends StatefulWidget {
  const _SavedView(this.saved, {required this.onClose});

  final Saved saved;
  final VoidCallback onClose;

  @override
  State<_SavedView> createState() => _SavedViewState();
}

class _SavedViewState extends State<_SavedView> {
  bool _isUndoing = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(Gaps.l, 0, Gaps.l, Gaps.l),
        child: PageWidth(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Icon(AppIcons.done,
                  size: 48, color: StatusColors.of(context).success),
              const SizedBox(height: Gaps.m),
              Semantics(
                liveRegion: true,
                child: Text(savedMessage(context, widget.saved),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleMedium),
              ),
              const SizedBox(height: Gaps.xl),
              Row(
                children: [
                  if (widget.saved.undo case final undo?) ...[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isUndoing
                            ? null
                            : () async {
                                setState(() => _isUndoing = true);
                                final isUndone =
                                    await attempt(context, () async {
                                  await undo();
                                  return true;
                                });
                                if (isUndone ?? false) return widget.onClose();
                                if (mounted) setState(() => _isUndoing = false);
                              },
                        child: const Text('Undo'),
                      ),
                    ),
                    const SizedBox(width: Gaps.m),
                  ],
                  Expanded(
                    child: FilledButton(
                        onPressed: widget.onClose, child: const Text('Close')),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
