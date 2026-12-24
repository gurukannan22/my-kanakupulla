import 'package:flutter/material.dart';

import '../theme.dart';
import 'control_animation.dart';

/// A round tick for checklists. It pops once when ticked and settles quietly
/// when cleared; items already ticked when the list opens stay still.
class TickMark extends StatelessWidget {
  const TickMark({super.key, required this.ticked, this.color});
  final bool ticked;

  /// Of the tick; green when null.
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final value = ticked ? 1.0 : 0.0;
    return Stack(
      alignment: Alignment.center,
      children: [
        Icon(Icons.radio_button_unchecked_rounded, color: K.muted),
        SpringValue(
          value: value,
          from: value,
          spring: releaseSpring,
          builder: (context, t, child) => Opacity(
            opacity: t.clamp(0.0, 1.0),
            child: Transform.scale(scale: .8 + .2 * t, child: child),
          ),
          child: Icon(Icons.check_circle_rounded, color: color ?? K.positive),
        ),
      ],
    );
  }
}
