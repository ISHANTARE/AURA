import 'package:aura/core/theme/accent.dart';
import 'package:aura/core/theme/app_theme.dart';
import 'package:aura/features/workspaces/presentation/workspace_look.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

double contrast(Color a, Color b) {
  final x = a.computeLuminance() + .05;
  final y = b.computeLuminance() + .05;
  return x > y ? x / y : y / x;
}

void main() {
  for (final accent in Accent.values) {
    for (final brightness in Brightness.values) {
      test('text is readable: ${accent.label}, ${brightness.name}', () {
        final theme = AppTheme.of(accent, brightness);
        final colors = theme.colorScheme;
        final status = theme.extension<StatusColors>()!;
        final surfaces = {
          'background': theme.scaffoldBackgroundColor,
          'card': colors.surfaceContainerLow,
          'sheet': colors.surfaceContainer,
          'high card': colors.surfaceContainerHigh,
        };
        final pairs = {
          for (final MapEntry(:key, value: surface) in surfaces.entries) ...{
            'text on $key': (colors.onSurface, surface),
            'quiet text on $key': (colors.onSurfaceVariant, surface),
            'accent on $key': (colors.primary, surface),
            'error on $key': (colors.error, surface),
            'success on $key': (status.success, surface),
            'warning on $key': (status.warning, surface),
            'event on $key': (status.event, surface),
            for (final (name, color) in [
              ('late', colors.error),
              ('event', status.event),
              ('accent', colors.primary),
            ])
              '$name on its tint on $key': (
                colors.onTint(color),
                Color.alphaBlend(colors.tint(color), surface)
              ),
          },
          'button': (colors.onPrimary, colors.primary),
          'chosen': (colors.onPrimaryContainer, colors.primaryContainer),
          'chosen tab': (
            colors.onSecondaryContainer,
            colors.secondaryContainer
          ),
          'dangerous button': (colors.onError, colors.error),
          'snack bar': (
            theme.snackBarTheme.contentTextStyle?.color ??
                colors.onInverseSurface,
            theme.snackBarTheme.backgroundColor ?? colors.inverseSurface
          ),
          'undo': (
            theme.snackBarTheme.actionTextColor ?? colors.inversePrimary,
            theme.snackBarTheme.backgroundColor ?? colors.inverseSurface
          ),
        };
        final weak = {
          for (final MapEntry(:key, value: (text, surface)) in pairs.entries)
            if (contrast(text, surface) < 4.5)
              key: contrast(text, surface).toStringAsFixed(2),
        };
        expect(weak, isEmpty);
      });
    }
  }

  // For icons, and for lines that show where something can be tapped.
  for (final accent in Accent.values) {
    for (final brightness in Brightness.values) {
      test('icons are visible: ${accent.label}, ${brightness.name}', () {
        final theme = AppTheme.of(accent, brightness);
        final colors = theme.colorScheme;
        final weak = {
          for (final surface in [
            theme.scaffoldBackgroundColor,
            colors.surfaceContainerLow,
            colors.surfaceContainer,
            colors.surfaceContainerHigh,
          ])
            for (final (name, color) in [
              ('outline', colors.outline),
              ('accent', colors.primary),
              ('quiet', colors.onSurfaceVariant),
            ])
              if (contrast(color, surface) < 3)
                '$name on $surface': contrast(color, surface),
          for (final MapEntry(key: hex, value: name) in workspaceColors.entries)
            if (contrast(
                    colors.onTint(colorFromHex(hex)),
                    Color.alphaBlend(colors.tint(colorFromHex(hex)),
                        colors.surfaceContainer)) <
                3)
              'workspace in $name': 'too weak',
        };
        expect(weak, isEmpty);
      });
    }
  }

  test('names saved by older versions still work', () {
    expect(Accent.byLabel('Cyber Cyan'), Accent.cyan);
    expect(Accent.byLabel('Lime'), Accent.indigo);
    expect(Accent.byLabel(null), Accent.indigo);
  });
}
