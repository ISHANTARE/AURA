import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../../core/theme/theme_provider.dart';
import '../widgets/voice_capture_overlay.dart';
import '../providers/capture_provider.dart';

/// Screen displayed inside AuraCaptureActivity with transparent background.
/// Shows ONLY the voice capture overlay embedded directly at bottom of screen.
class FloatingCaptureOverlayScreen extends ConsumerStatefulWidget {
  const FloatingCaptureOverlayScreen({super.key});

  @override
  ConsumerState<FloatingCaptureOverlayScreen> createState() =>
      _FloatingCaptureOverlayScreenState();
}

class _FloatingCaptureOverlayScreenState
    extends ConsumerState<FloatingCaptureOverlayScreen> {
  static const _captureActivityChannel = MethodChannel('aura/capture_activity');

  /// Whether AuraCaptureActivity says this screen is really on display.
  bool _onDisplay = false;

  @override
  void initState() {
    super.initState();
    ref.read(themeModeProvider.notifier).reloadThemeMode();
    ref.read(themeAccentProvider.notifier).reloadAccent();

    // Never start the microphone from here. This screen is also built in the
    // hidden engine that MainActivity prepares on every launch. A message sent
    // before this handler exists is buffered by Flutter and delivered now.
    _captureActivityChannel.setMethodCallHandler((call) async {
      switch (call.method) {
        case 'restartCapture':
          await _onDisplayed();
        case 'captureHidden':
          _onDisplay = false;
          // This engine is kept, so a page left open over the sheet, such as
          // the privacy policy, would still cover it at the next tap.
          if (mounted) Navigator.of(context).popUntil((r) => r.isFirst);
          await ref.read(captureProvider.notifier).onSheetHidden();
      }
      return null;
    });
  }

  @override
  void dispose() {
    _captureActivityChannel.setMethodCallHandler(null);
    super.dispose();
  }

  Future<void> _onDisplayed() async {
    _onDisplay = true;
    ref.read(themeModeProvider.notifier).reloadThemeMode();
    ref.read(themeAccentProvider.notifier).reloadAccent();
    await ref.read(captureProvider.notifier).cancelCapture();
    if (mounted && _onDisplay) {
      await ref.read(captureProvider.notifier).startCapture();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Stack(
        children: [
          // Background dismiss gesture detector
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () async {
                await ref.read(captureProvider.notifier).cancelCapture();
                if (context.mounted) {
                  await VoiceCaptureOverlay.closeOverlay(context);
                }
              },
              child: Container(
                color: Colors.black.withValues(alpha: 0.4),
              ),
            ),
          ),
          // Direct embedded VoiceCaptureOverlay at bottom — autoStart:false
          // because FloatingCaptureOverlayScreen manages the start lifecycle.
          const Align(
            alignment: Alignment.bottomCenter,
            child: VoiceCaptureOverlay(autoStart: false),
          ),
        ],
      ),
    );
  }
}

