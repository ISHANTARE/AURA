import 'package:flutter/material.dart';

import '../theme/app_theme.dart';

/// The bar at the bottom. The page in front is a coloured pill with its name,
/// the others are icons. Hold one to see its name; a screen reader says it.
class PillBar extends StatelessWidget {
  const PillBar({
    super.key,
    required this.tabs,
    required this.selected,
    required this.onSelected,
  });

  final List<(IconData, String)> tabs;
  final int selected;
  final ValueChanged<int> onSelected;

  /// The least that a finger can hit.
  static const _target = 48.0;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      shape: Border(top: BorderSide(color: colors.outlineVariant)),
      child: SafeArea(
        top: false,
        child: SizedBox(
          height: 60,
          // Beside four icons there is no room for a very large name.
          child: MediaQuery.withClampedTextScaling(
            maxScaleFactor: 1.3,
            child: LayoutBuilder(
              builder: (context, box) => Row(
                children: [
                  for (final (i, (icon, name)) in tabs.indexed)
                    if (i == selected)
                      ConstrainedBox(
                        constraints: BoxConstraints(
                            maxWidth:
                                box.maxWidth - _target * (tabs.length - 1)),
                        child: _tab(context, i, icon, name),
                      )
                    else
                      Expanded(child: _tab(context, i, icon, name)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _tab(BuildContext context, int index, IconData icon, String name) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isSelected = index == selected;
    final color = isSelected ? colors.onPrimaryContainer : colors.outline;
    final place = MaterialLocalizations.of(context)
        .tabLabel(tabIndex: index + 1, tabCount: tabs.length);
    return Tooltip(
      message: name,
      excludeFromSemantics: true,
      child: Semantics(
        container: true,
        button: true,
        selected: isSelected,
        label: '$name\n$place',
        excludeSemantics: true,
        onTap: () => onSelected(index),
        child: InkWell(
          onTap: () => onSelected(index),
          borderRadius: BorderRadius.circular(22),
          child: Center(
            widthFactor: isSelected ? 1 : null,
            child: AnimatedContainer(
              duration: const Duration(milliseconds: 200),
              height: 44,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              padding: isSelected
                  ? const EdgeInsets.symmetric(horizontal: Gaps.m)
                  : null,
              decoration: BoxDecoration(
                color: isSelected ? colors.primaryContainer : null,
                borderRadius: BorderRadius.circular(22),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 22, color: color),
                  if (isSelected) ...[
                    const SizedBox(width: 6),
                    Flexible(
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          name,
                          maxLines: 1,
                          style: theme.textTheme.labelSmall?.copyWith(
                              color: color, fontWeight: FontWeight.w600),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
