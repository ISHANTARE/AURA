import 'package:flutter/material.dart';

import 'accent.dart';

/// Space between things, in steps of four.
abstract final class Gaps {
  static const double xs = 4;
  static const double s = 8;
  static const double m = 12;
  static const double l = 16;
  static const double xl = 24;
  static const double xxl = 32;

  /// Room for the floating button below a list.
  static const double fab = 96;
}

/// Colours that Material has no name for.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({required this.success, required this.warning});

  final Color success;
  final Color warning;

  static StatusColors of(BuildContext context) =>
      Theme.of(context).extension<StatusColors>()!;

  @override
  StatusColors copyWith({Color? success, Color? warning}) => StatusColors(
        success: success ?? this.success,
        warning: warning ?? this.warning,
      );

  @override
  StatusColors lerp(StatusColors? other, double t) => other == null
      ? this
      : StatusColors(
          success: Color.lerp(success, other.success, t)!,
          warning: Color.lerp(warning, other.warning, t)!,
        );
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
        primaryContainer: Color.alphaBlend(primary.withAlpha(56), surface),
        onPrimaryContainer: Color.lerp(primary, Colors.white, .55)!,
        secondary: const Color(0xFFC3C7DC),
        onSecondary: surface,
        secondaryContainer: Color.alphaBlend(primary.withAlpha(56), surface),
        onSecondaryContainer: Color.lerp(primary, Colors.white, .55)!,
        error: const Color(0xFFFF8A8A),
        onError: surface,
        errorContainer: const Color(0xFF3A1D22),
        onErrorContainer: const Color(0xFFFFC9C9),
        surface: surface,
        onSurface: const Color(0xFFF0F0F5),
        onSurfaceVariant: const Color(0xFFA6AABF),
        surfaceContainerLowest: const Color(0xFF08090D),
        surfaceContainerLow: const Color(0xFF14161D),
        surfaceContainer: const Color(0xFF181B23),
        surfaceContainerHigh: const Color(0xFF1D202A),
        surfaceContainerHighest: const Color(0xFF262A36),
        outline: const Color(0xFF787D96),
        outlineVariant: const Color(0xFF2A2D3A),
        inverseSurface: const Color(0xFFE6E7EE),
        onInverseSurface: const Color(0xFF1D202A),
        inversePrimary: accent.onLight,
      ),
      const StatusColors(
        success: Color(0xFF63D49A),
        warning: Color(0xFFF5C26B),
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
        surface: const Color(0xFFF6F6FA),
        onSurface: const Color(0xFF15161C),
        onSurfaceVariant: const Color(0xFF555A70),
        surfaceContainerLowest: Colors.white,
        surfaceContainerLow: Colors.white,
        surfaceContainer: const Color(0xFFF0F0F6),
        surfaceContainerHigh: const Color(0xFFE9EAF1),
        surfaceContainerHighest: const Color(0xFFE1E2EB),
        outline: const Color(0xFF787D93),
        outlineVariant: const Color(0xFFDCDEE8),
        inverseSurface: const Color(0xFF262A36),
        onInverseSurface: const Color(0xFFF0F0F5),
        inversePrimary: accent.onDark,
      ),
      const StatusColors(
        success: Color(0xFF19754A),
        warning: Color(0xFF8A5A00),
      ),
    );
  }

  static ThemeData _build(ColorScheme colors, StatusColors status) {
    final base = ThemeData(colorScheme: colors);
    final text = base.textTheme;
    TextStyle style(TextStyle? of, double size, FontWeight weight,
            {double height = 1.35, Color? color}) =>
        of!.copyWith(
          fontSize: size,
          fontWeight: weight,
          height: height,
          letterSpacing: 0,
          color: color ?? colors.onSurface,
        );
    final quiet = colors.onSurfaceVariant;
    final textTheme = text.copyWith(
      displaySmall: style(text.displaySmall, 34, FontWeight.w300, height: 1.1),
      headlineMedium:
          style(text.headlineMedium, 26, FontWeight.w700, height: 1.2),
      headlineSmall:
          style(text.headlineSmall, 22, FontWeight.w700, height: 1.25),
      titleLarge: style(text.titleLarge, 20, FontWeight.w600, height: 1.25),
      titleMedium: style(text.titleMedium, 16, FontWeight.w600),
      titleSmall: style(text.titleSmall, 14, FontWeight.w600),
      bodyLarge: style(text.bodyLarge, 16, FontWeight.w400, height: 1.45),
      bodyMedium: style(text.bodyMedium, 14, FontWeight.w400, height: 1.45),
      bodySmall: style(text.bodySmall, 13, FontWeight.w400, color: quiet),
      labelLarge: style(text.labelLarge, 15, FontWeight.w600),
      labelMedium: style(text.labelMedium, 13, FontWeight.w600, color: quiet),
      labelSmall: style(text.labelSmall, 12, FontWeight.w500, color: quiet),
    );

    const buttonSize = Size(64, 48);
    final buttonShape =
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(14));
    final cardShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(18),
      side: BorderSide(color: colors.outlineVariant),
    );
    OutlineInputBorder border(Color color, [double width = 1]) =>
        OutlineInputBorder(
          borderRadius: BorderRadius.circular(14),
          borderSide: BorderSide(color: color, width: width),
        );

    return base.copyWith(
      scaffoldBackgroundColor: colors.surface,
      textTheme: textTheme,
      extensions: [status],
      appBarTheme: AppBarTheme(
        backgroundColor: colors.surface,
        scrolledUnderElevation: 0,
        centerTitle: false,
        titleTextStyle: textTheme.titleLarge,
      ),
      cardTheme: CardThemeData(
        color: colors.surfaceContainerLow,
        elevation: 0,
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
          textStyle: textTheme.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          shape: buttonShape,
          side: BorderSide(color: colors.outline),
          textStyle: textTheme.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, 48),
          shape: buttonShape,
          textStyle: textTheme.labelLarge,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          selectedBackgroundColor: colors.primaryContainer,
          selectedForegroundColor: colors.onPrimaryContainer,
          side: BorderSide(color: colors.outlineVariant),
          textStyle: textTheme.labelMedium,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: colors.primary,
        foregroundColor: colors.onPrimary,
        elevation: 2,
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
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: colors.surfaceContainerLow,
        indicatorColor: colors.primaryContainer,
        height: 68,
        labelTextStyle: WidgetStateProperty.resolveWith((states) =>
            textTheme.labelSmall!.copyWith(
                color: states.contains(WidgetState.selected)
                    ? colors.onSurface
                    : quiet)),
        iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
            color: states.contains(WidgetState.selected)
                ? colors.onPrimaryContainer
                : quiet)),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: colors.surfaceContainer,
        modalBackgroundColor: colors.surfaceContainer,
        showDragHandle: true,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: colors.surfaceContainerHigh,
        titleTextStyle: textTheme.titleLarge,
        contentTextStyle: textTheme.bodyMedium,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: colors.inverseSurface,
        contentTextStyle:
            textTheme.bodyMedium?.copyWith(color: colors.onInverseSurface),
        actionTextColor: colors.inversePrimary,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      ),
    );
  }
}
