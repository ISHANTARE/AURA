import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/constants/colors.dart';
import '../../../../core/constants/spacing.dart';
import '../../../../core/constants/typography.dart';
import 'bento_card.dart';

/// Bento Row 1 Left â€” URGENT cell.
/// Shows up to 3 tasks due today or overdue.
class UrgentCell extends StatelessWidget {
  const UrgentCell({
    super.key,
    required this.items,
    this.onTap,
  });

  /// Each item: {title, deadline, isOverdue}
  final List<Map<String, dynamic>> items;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return BentoCard(
      onTap: onTap,
      padding: const EdgeInsets.all(AuraSpacing.md),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // â”€â”€ Header â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          Row(
            children: [
              Text('URGENT', style: AuraTypography.label),
              const Spacer(),
              if (items.isNotEmpty)
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: AuraColors.accentRed,
                    shape: BoxShape.circle,
                  ),
                ),
            ],
          ),
          const SizedBox(height: AuraSpacing.sm),

          // â”€â”€ Divider â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          Container(height: 1, color: AuraColors.borderOf(context)),
          const SizedBox(height: AuraSpacing.sm),

          // â”€â”€ Content â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€
          if (items.isEmpty)
            Expanded(
              child: Center(
                child: Text(
                  'Nothing urgent.\nGood work.',
                  style: AuraTypography.body.copyWith(
                    fontStyle: FontStyle.italic,
                  ),
                  textAlign: TextAlign.center,
                ),
              ),
            )
          else
            Expanded(
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: items.take(2).map((item) => _UrgentItem(item: item)).toList(),
              ),
            ),
        ],
      ),
    );
  }
}

class _UrgentItem extends StatelessWidget {
  const _UrgentItem({required this.item});
  final Map<String, dynamic> item;

  @override
  Widget build(BuildContext context) {
    final isOverdue = item['isOverdue'] as bool? ?? false;
    return Padding(
      padding: const EdgeInsets.only(bottom: AuraSpacing.xs),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Priority stripe
          Container(
            width: AuraSpacing.priorityStripe,
            height: 32,
            color: isOverdue ? AuraColors.accentRed : AuraColors.accentOrange,
          ),
          const SizedBox(width: AuraSpacing.sm),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item['title'] as String? ?? '',
                  style: AuraTypography.cardTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                Text(
                  item['deadline'] as String? ?? '',
                  style: AuraTypography.overline,
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

// â”€â”€ ORB CELL â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€â”€

/// Bento Row 1 Right â€” Orb call-to-action cell.
/// Static representation of the floating orb (not the actual draggable orb).
class OrbCell extends StatefulWidget {
  const OrbCell({super.key, required this.onTap});
  final VoidCallback onTap;

  @override
  State<OrbCell> createState() => _OrbCellState();
}

class _OrbCellState extends State<OrbCell> with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnim;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
    _pulseAnim = Tween<double>(begin: 0.85, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return BentoCard(
      onTap: () {
        HapticFeedback.mediumImpact();
        widget.onTap();
      },
      padding: EdgeInsets.zero,
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          // Orb with pulse animation
          AnimatedBuilder(
            animation: _pulseAnim,
            builder: (context, child) => Transform.scale(
              scale: _pulseAnim.value,
              child: child,
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Glow
                Container(
                  width: AuraSpacing.orbSize + 16,
                  height: AuraSpacing.orbSize + 16,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    boxShadow: [
                      BoxShadow(
                        color: AuraColors.orbGlow,
                        blurRadius: 24,
                        spreadRadius: 8,
                      ),
                    ],
                  ),
                ),
                // Orb body
                Container(
                  width: AuraSpacing.orbSize,
                  height: AuraSpacing.orbSize,
                  decoration: BoxDecoration(
                    color: Theme.of(context).colorScheme.primary,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: Colors.white.withValues(alpha: 0.3),
                      width: 2,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: Theme.of(context).colorScheme.primary.withValues(alpha: 0.4),
                        blurRadius: 16,
                        spreadRadius: 2,
                      ),
                    ],
                  ),
                  child: Center(
                    child: Text('A', style: AuraTypography.orbLabel),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: AuraSpacing.sm),
          Text('Tap to capture', style: AuraTypography.label),
        ],
      ),
    );
  }
}
