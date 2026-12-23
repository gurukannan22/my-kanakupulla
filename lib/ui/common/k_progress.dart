import 'package:flutter/material.dart';

import '../theme.dart';
import 'control_animation.dart';

/// Thin meter that springs to its value and keeps momentum when retargeted.
class KProgress extends StatelessWidget {
  const KProgress(this.value, {super.key, this.track, this.fill});
  final double value;
  final Color? track;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    return ClipRRect(
      borderRadius: BorderRadius.circular(K.rBar),
      child: SpringValue(
        value: target,
        builder: (context, v, _) => LinearProgressIndicator(
          value: v.clamp(0.0, 1.0),
          minHeight: 6,
          borderRadius: BorderRadius.circular(K.rBar),
          backgroundColor: track ?? K.track,
          valueColor: AlwaysStoppedAnimation(fill ?? K.positive),
          semanticsValue: '${(target * 100).round()}%',
        ),
      ),
    );
  }
}
