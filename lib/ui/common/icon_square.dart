import 'package:flutter/material.dart';

import '../theme.dart';

/// Tonal icon tile: one flat tint, no rim, so it sits cleanly on light and
/// dark surfaces and paints in a single pass.
class IconSquare extends StatelessWidget {
  const IconSquare(
    this.icon, {
    super.key,
    this.tone,
    this.size = 36,
    this.radius = K.rSm,
  });
  final IconData icon;
  final Tone? tone;
  Tone get _tone => tone ?? K.sage;
  final double size, radius;

  @override
  Widget build(BuildContext context) => SizedBox.square(
    dimension: size,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: _tone.bg,
        borderRadius: BorderRadius.circular(radius),
      ),
      child: Icon(icon, size: size * .5, color: _tone.fg),
    ),
  );
}
