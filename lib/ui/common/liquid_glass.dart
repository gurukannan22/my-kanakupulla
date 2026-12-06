import 'package:flutter/material.dart';

import '../theme.dart';
import 'glass_press.dart';

/// An opaque inset surface avoids one offscreen blur pass for every list row.
class LiquidGlass extends StatelessWidget {
  const LiquidGlass({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(K.pad),
    this.color,
    this.borderColor,
    this.radius = K.radius,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;
  final Color? color, borderColor;
  final double radius;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final highContrast = MediaQuery.highContrastOf(context);
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(radius),
      side: BorderSide(
        color: highContrast ? K.muted : (borderColor ?? K.border),
        width: highContrast ? 1.25 : .65,
      ),
    );
    return GlassPress(
      onTap: onTap,
      child: Material(
        color: color ?? K.surface,
        shape: shape,
        clipBehavior: Clip.antiAlias,
        child: Padding(padding: padding, child: child),
      ),
    );
  }
}
