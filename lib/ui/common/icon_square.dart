import 'package:flutter/material.dart';

import '../theme.dart';

class IconSquare extends StatelessWidget {
  const IconSquare(
    this.icon, {
    super.key,
    this.tone,
    this.size = 36,
    this.radius = 10,
  });
  final IconData icon;
  final Tone? tone;
  Tone get _tone => tone ?? K.sage;
  final double size, radius;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      gradient: LinearGradient(
        begin: Alignment.topLeft,
        end: Alignment.bottomRight,
        colors: [
          _tone.bg,
          Color.lerp(_tone.bg, Colors.white, 0.35) ?? _tone.bg,
        ],
      ),
      borderRadius: BorderRadius.circular(radius + 2),
      border: Border.all(
        color: Colors.white.withValues(alpha: 0.8),
        width: 0.9,
      ),
    ),
    child: Icon(icon, size: size * .5, color: _tone.fg),
  );
}
