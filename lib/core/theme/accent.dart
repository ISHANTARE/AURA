import 'dart:ui';

/// The colour the user picks for buttons, headings and the orb.
enum Accent {
  indigo('Indigo', Color(0xFF8276F2), Color(0xFF5546D0)),
  cyan('Cyan', Color(0xFF22D3EE), Color(0xFF0B6B7D)),
  purple('Purple', Color(0xFFC084FC), Color(0xFF8632CC)),
  orange('Orange', Color(0xFFFF9966), Color(0xFFA8431A)),
  rose('Rose', Color(0xFFF472B6), Color(0xFFB12A72));

  const Accent(this.label, this.onDark, this.onLight);

  /// Saved in preferences, so never change it.
  final String label;

  /// Bright enough to be read on dark surfaces.
  final Color onDark;

  /// Dark enough to be read on light surfaces.
  final Color onLight;

  /// Older versions saved longer names, such as "Cyber Cyan".
  static Accent byLabel(String? label) => values.firstWhere(
        (a) => label == a.label || (_oldLabels[label ?? ''] ?? '') == a.label,
        orElse: () => indigo,
      );

  static const _oldLabels = {
    'Cyber Cyan': 'Cyan',
    'Electric Purple': 'Purple',
    'Sunset Orange': 'Orange',
    'Rose Gold': 'Rose',
  };
}
