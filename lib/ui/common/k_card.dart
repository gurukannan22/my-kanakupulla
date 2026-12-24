import 'package:flutter/material.dart';

import '../theme.dart';
import 'glass_press.dart';
import 'row_inset.dart';

/// Outlined content card with optional tactile spring press feedback.
class KCard extends StatelessWidget {
  const KCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(K.s4),
    this.color,
    this.borderColor,
    this.radius = K.radius,
    this.onTap,
    this.haptic = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color? borderColor;
  final double radius;
  final VoidCallback? onTap;
  final bool haptic;

  @override
  Widget build(BuildContext context) {
    final card = Material(
      color: color ?? K.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(
          color: borderColor ?? (color == null ? K.border : Colors.transparent),
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: padding,
        child: padding == EdgeInsets.zero
            ? RowInset(value: K.pad, child: child)
            : RowInset(value: 0, child: child),
      ),
    );
    if (onTap == null) return card;
    return GlassPress(onTap: onTap, haptic: haptic, child: card);
  }
}
