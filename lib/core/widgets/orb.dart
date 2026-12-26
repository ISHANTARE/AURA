import 'package:flutter/material.dart';

/// AURA's own sign: a round "A" to tap and speak.
///
/// On Home it is filled and glows. Where it floats over a list it is a ring, so
/// that it covers less. The floating button over other apps looks the same: see
/// `OrbView.kt`.
class Orb extends StatelessWidget {
  const Orb({super.key, this.size = 56, this.isRing = false});

  final double size;
  final bool isRing;

  /// Behind the letter of a ring, in both themes.
  static const _night = Color(0xFF1A1730);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: isRing ? _night : colors.primary,
        border: Border.all(
          color: isRing ? colors.primary : Colors.white38,
          width: isRing ? 3 : 2,
        ),
        boxShadow: [
          BoxShadow(
            color: isRing ? Colors.black38 : colors.primary.withAlpha(110),
            blurRadius: isRing ? 8 : 20,
            spreadRadius: isRing ? 0 : 2,
          ),
        ],
      ),
      // It is a picture, so it does not grow with the text.
      child: Text(
        'A',
        textScaler: TextScaler.noScaling,
        style: theme.textTheme.titleLarge?.copyWith(
          fontSize: size * .4,
          height: 1,
          fontWeight: FontWeight.w800,
          color: isRing ? Colors.white : colors.onPrimary,
        ),
      ),
    );
  }
}

/// Lets the orb breathe, unless the phone is set to show no animations.
class Breathing extends StatefulWidget {
  const Breathing({super.key, required this.child});

  final Widget child;

  @override
  State<Breathing> createState() => _BreathingState();
}

class _BreathingState extends State<Breathing>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
      vsync: this, duration: const Duration(seconds: 2), value: 1);
  late final _scale =
      CurvedAnimation(parent: _controller, curve: Curves.easeInOut)
          .drive(Tween(begin: .88, end: 1.0));

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _controller.value = 1;
    } else if (!_controller.isAnimating) {
      _controller.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(
      child: ScaleTransition(scale: _scale, child: widget.child));
}
