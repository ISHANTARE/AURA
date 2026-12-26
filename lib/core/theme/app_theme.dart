import 'package:flutter/material.dart';

import 'accent.dart';
import 'app_icons.dart';

/// Space between things, in steps of four.
abstract final class Gaps {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Room for the floating buttons below a list.
  static const double fab = 152;

  /// Room for a message below a list without such buttons.
  static const double message = 88;
}

/// Colours that Material has no name for.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({
    required this.success,
    required this.warning,
    required this.event,
  });

  final Color success;
  final Color warning;

  /// Tells events from tasks, which have the accent colour.
  final Color event;

  static StatusColors of(BuildContext context) =>
      Theme.of(context).extension<StatusColors>()!;

  @override
  StatusColors copyWith({Color? success, Color? warning, Color? event}) =>
      StatusColors(
        success: success ?? this.success,
        warning: warning ?? this.warning,
        event: event ?? this.event,
      );

  @override
  StatusColors lerp(StatusColors? other, double t) => other == null
      ? this
      : StatusColors(
          success: Color.lerp(success, other.success, t)!,
          warning: Color.lerp(warning, other.warning, t)!,
          event: Color.lerp(event, other.event, t)!,
        );
}

/// A pale wash of a colour, for what has a colour of its own: the time of an
/// item, the icon of a workspace.
extension Tints on ColorScheme {
  Color tint(Color color) =>
      color.withAlpha(brightness == Brightness.dark ? 38 : 28);

  /// The colour moved towards the text until it can be read on its own tint.
  Color onTint(Color color) => Color.lerp(color, onSurface, .3)!;
}

/// The only place that defines colours and text styles. Widgets take both from
/// `Theme.of(context)`.
abstract final class AppTheme {
  static ThemeData of(Accent accent, Brightness brightness) =>
      brightness == Brightness.dark ? _dark(accent) : _light(accent);

  static ThemeData _dark(Accent accent) {
    const surface = Color(0xFF0D0F14);
    final primary = accent.onDark;
    return _build(
      ColorScheme(
        brightness: Brightness.dark,
        primary: primary,
        onPrimary: surface,
        primaryContainer: Color.alphaBlend(primary.withAlpha(48), surface),
        onPrimaryContainer: Color.lerp(primary, Colors.white, .3)!,
        secondary: const Color(0xFFC3C7DC),
        onSecondary: surface,
        secondaryContainer: Color.alphaBlend(primary.withAlpha(48), surface),
        onSecondaryContainer: Color.lerp(primary, Colors.white, .3)!,
        error: const Color(0xFFFF5C72),
        onError: surface,
        errorContainer: const Color(0xFF3A1D22),
        onErrorContainer: const Color(0xFFFFC9C9),
        surface: surface,
        onSurface: const Color(0xFFF0F0F5),
        onSurfaceVariant: const Color(0xFF8A8EA8),
        surfaceContainerLowest: const Color(0xFF08090D),
        surfaceContainerLow: const Color(0xFF13151C),
        surfaceContainer: const Color(0xFF1C1F2B),
        surfaceContainerHigh: const Color(0xFF1C1F2B),
        surfaceContainerHighest: const Color(0xFF2A2D3E),
        outline: const Color(0xFF787D96),
        outlineVariant: const Color(0xFF2A2D3E),
        // Messages are dark in both themes, so nothing is inverted here.
        inverseSurface: const Color(0xFF1C1F2B),
        onInverseSurface: const Color(0xFFF0F0F5),
        inversePrimary: primary,
      ),
      const StatusColors(
        success: Color(0xFF4ADE80),
        warning: Color(0xFFFF9966),
        event: Color(0xFF4FC3F7),
      ),
    );
  }

  static ThemeData _light(Accent accent) {
    final primary = accent.onLight;
    return _build(
      ColorScheme(
        brightness: Brightness.light,
        primary: primary,
        onPrimary: Colors.white,
        primaryContainer: Color.alphaBlend(primary.withAlpha(28), Colors.white),
        onPrimaryContainer: Color.lerp(primary, Colors.black, .35)!,
        secondary: const Color(0xFF4A4F66),
        onSecondary: Colors.white,
        secondaryContainer:
            Color.alphaBlend(primary.withAlpha(28), Colors.white),
        onSecondaryContainer: Color.lerp(primary, Colors.black, .35)!,
        error: const Color(0xFFB3261E),
        onError: Colors.white,
        errorContainer: const Color(0xFFFBE4E2),
        onErrorContainer: const Color(0xFF6E1410),
        surface: const Color(0xFFF6F8FA),
        onSurface: const Color(0xFF0F172A),
        onSurfaceVariant: const Color(0xFF475569),
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: Colors.white,
        surfaceContainer: const Color(0xFFEFF2F6),
        surfaceContainerHigh: const Color(0xFFEFF2F6),
        surfaceContainerHighest: const Color(0xFFE2E8F0),
        outline: const Color(0xFF64748B),
        outlineVariant: const Color(0xFFCBD5E1),
        inverseSurface: const Color(0xFF1C1F2B),
        onInverseSurface: const Color(0xFFF0F0F5),
        inversePrimary: accent.onDark,
      ),
      const StatusColors(
        success: Color(0xFF19754A),
        warning: Color(0xFF8A5A00),
        event: Color(0xFF0369A1),
      ),
    );
  }

  static ThemeData _build(ColorScheme colors, StatusColors status) {
    final base = ThemeData(colorScheme: colors, fontFamily: 'Inter');
    final text = base.textTheme;
    TextStyle style(TextStyle? of, double size, FontWeight weight,
            {double height = 1.4, double spacing = 0, Color? color}) =>
        of!.copyWith(
          fontSize: size,
          fontWeight: weight,
          height: height,
          letterSpacing: spacing,
          color: color ?? colors.onSurface,
        );
    final quiet = colors.onSurfaceVariant;
    final textTheme = text.copyWith(
      displaySmall: style(text.displaySmall, 28, FontWeight.w700, height: 1.2),
      headlineMedium:
          style(text.headlineMedium, 26, FontWeight.w700, height: 1.2),
      headlineSmall:
          style(text.headlineSmall, 22, FontWeight.w800, height: 1.1),
      titleLarge: style(text.titleLarge, 20, FontWeight.w600, height: 1.3),
      titleMedium: style(text.titleMedium, 16, FontWeight.w600),
      titleSmall: style(text.titleSmall, 14, FontWeight.w600),
      bodyLarge: style(text.bodyLarge, 15, FontWeight.w400, height: 1.45),
      bodyMedium: style(text.bodyMedium, 14, FontWeight.w400, height: 1.45),
      bodySmall: style(text.bodySmall, 13, FontWeight.w400, color: quiet),
      labelLarge: style(text.labelLarge, 15, FontWeight.w600),
      // For headings and names in capitals, which need air between the letters.
      labelMedium: style(text.labelMedium, 12, FontWeight.w600,
          spacing: 1, color: quiet),
      labelSmall: style(text.labelSmall, 12, FontWeight.w500,
          spacing: .3, color: quiet),
    );

    const buttonSize = Size(64, 52);
    final buttonText = textTheme.labelLarge!
        .copyWith(fontWeight: FontWeight.w700, letterSpacing: .3);
    final buttonShape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(12));
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(16),
      side: BorderSide(color: colors.outlineVariant),
    );
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      scaffoldBackgroundColor: colors.surface,
      textTheme: textTheme,
      extensions: [status],
      actionIconTheme: ActionIconThemeData(
          backButtonIconBuilder: (context) => Icon(AppIcons.goBack,
              semanticLabel:
                  MaterialLocalizations.of(context).backButtonTooltip)),
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: colors.surfaceContainerLow,
        // On a dark page a shadow cannot be seen.
        elevation: colors.brightness == Brightness.light ? 2 : 0,
        shadowColor: Colors.black38,
        margin: EdgeInsets.zero,
        clipBehavior: Clip.antiAlias,
        shape: cardShape,
      ),
      listTileTheme: ListTileThemeData(
        iconColor: colors.onSurfaceVariant,
        titleTextStyle: textTheme.bodyLarge,
        subtitleTextStyle: textTheme.bodySmall,
      ),
      dividerTheme: DividerThemeData(
          color: colors.outlineVariant, space: 1, thickness: 1),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          shape: buttonShape,
          textStyle: buttonText,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          shape: buttonShape,
          side: BorderSide(color: colors.primary),
          textStyle: buttonText,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(fontSize: 14),
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: colors.primaryContainer,
          selectedForegroundColor: colors.onPrimaryContainer,
          side: BorderSide(color: colors.outlineVariant),
          shape: buttonShape,
          textStyle: textTheme.labelLarge?.copyWith(fontSize: 13),
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        elevation: 4,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
      checkboxTheme: CheckboxThemeData(
        side: BorderSide(color: colors.outline, width: 1.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(5)),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: colors.surfaceContainerLow,
        hintStyle: textTheme.bodyLarge?.copyWith(color: quiet),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: Gaps.l, vertical: 14),
        enabledBorder: border(colors.outlineVariant),
        focusedBorder: border(colors.primary, 2),
        errorBorder: border(colors.error),
        focusedErrorBorder: border(colors.error, 2),
        disabledBorder: border(colors.outlineVariant),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: colors.surfaceContainerLow,
        selectedColor: colors.primaryContainer,
        side: BorderSide(color: colors.outlineVariant),
        labelStyle: textTheme.bodyMedium,
        secondaryLabelStyle:
            textTheme.bodyMedium?.copyWith(color: colors.onPrimaryContainer),
        checkmarkColor: colors.onPrimaryContainer,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceContainer,
        modalBackgroundColor: colors.surfaceContainer,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: BorderSide(color: colors.outlineVariant),
        ),
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.inverseSurface,
        contentTextStyle:
            textTheme.bodyMedium?.copyWith(color: colors.onInverseSurface),
        actionTextColor: colors.inversePrimary,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.outline.withAlpha(90)),
        ),
      ),
    );
  }
}
