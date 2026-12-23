import 'package:flutter/material.dart';

import '../theme.dart';
import 'glass_press.dart';

/// Grouped content card with optional tactile spring press feedback.
class KCard extends StatelessWidget {
  const KCard({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(K.pad),
    this.color,
    this.borderColor = Colors.transparent,
    this.radius = K.radius,
    this.onTap,
    this.haptic = false,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color;
  final Color borderColor;
  final double radius;
  final VoidCallback? onTap;
  final bool haptic;

  @override
  Widget build(BuildContext context) {
    final card = Material(
      color: color ?? K.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(padding: padding, child: child),
    );
    // Tinted cards sit flat; only plain surfaces lift off the page.
    final lifted = color == null && K.cardShadow.isNotEmpty
        ? DecoratedBox(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(radius),
              boxShadow: K.cardShadow,
            ),
            child: card,
          )
        : card;
    if (onTap == null) return lifted;
    return GlassPress(onTap: onTap, haptic: haptic, child: lifted);
  }
}
