import 'package:flutter/material.dart';

import '../../../database/app_database.dart';

/// Icons for workspaces, by the name that is saved.
const Map<String, IconData> workspaceIcons = {
  'folder': Icons.folder_outlined,
  'school': Icons.school_outlined,
  'work': Icons.work_outline,
  'home': Icons.home_outlined,
  'health': Icons.favorite_outline,
  'money': Icons.savings_outlined,
  'travel': Icons.flight_outlined,
  'people': Icons.people_outline,
  'idea': Icons.lightbulb_outline,
  'goal': Icons.flag_outlined,
  'code': Icons.code,
  'shopping': Icons.shopping_bag_outlined,
};

/// Names that versions before 2.2 saved.
const Map<String, String> _oldNames = {
  'college': 'school',
  'gate': 'goal',
  'personal': 'home',
  'finance': 'money',
  'projects': 'code',
  'placement': 'work',
  'research': 'idea',
  'briefcase': 'work',
  'book': 'school',
};

/// Colours for workspaces, with the names that a screen reader says.
const Map<String, String> workspaceColors = {
  '#7B6FF0': 'Violet',
  '#3B82F6': 'Blue',
  '#22B8CF': 'Turquoise',
  '#22A06B': 'Green',
  '#E0A100': 'Yellow',
  '#F2762E': 'Orange',
  '#E5484D': 'Red',
  '#E0559B': 'Pink',
  '#A162E8': 'Purple',
  '#7C8296': 'Grey',
};

extension WorkspaceLook on Workspace {
  IconData get icon =>
      workspaceIcons[_oldNames[iconKey] ?? iconKey] ?? Icons.folder_outlined;

  Color get color => colorFromHex(colorHex);
}

Color colorFromHex(String hex) {
  final value = int.tryParse(hex.replaceFirst('#', ''), radix: 16);
  return value == null ? const Color(0xFF7B6FF0) : Color(0xFF000000 | value);
}

/// The icon of a workspace on a tint of its colour.
class WorkspaceBadge extends StatelessWidget {
  const WorkspaceBadge({
    super.key,
    required this.icon,
    required this.color,
    this.size = 40,
  });

  WorkspaceBadge.of(Workspace workspace, {Key? key, double size = 40})
      : this(
          key: key,
          icon: workspace.icon,
          color: workspace.color,
          size: size,
        );

  final IconData icon;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color.withAlpha(isDark ? 46 : 36),
        borderRadius: BorderRadius.circular(size * .3),
      ),
      child: Icon(
        icon,
        size: size * .55,
        // The chosen colour, moved towards the text until it can be read.
        color: Color.lerp(
            color, isDark ? Colors.white : Colors.black, isDark ? .35 : .4),
      ),
    );
  }
}
