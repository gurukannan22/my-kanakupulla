import 'package:flutter/material.dart';

import '../theme.dart';
import 'control_animation.dart';
import 'page_tint.dart';

/// A thick rounded meter. It springs to its value and keeps momentum when retargeted.
class KProgress extends StatelessWidget {
  const KProgress(
    this.value, {
    super.key,
    this.track,
    this.fill,
    this.label,
    this.valueLabel,
  });

  /// Spoken name and value.
  final String? label, valueLabel;
  final double value;
  final Color? track;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    return SpringValue(
      value: target,
      builder: (context, v, _) => LinearProgressIndicator(
        value: v.clamp(0.0, 1.0),
        minHeight: 8,
        borderRadius: BorderRadius.circular(K.rPill),
        backgroundColor: track ?? K.track,
        valueColor: AlwaysStoppedAnimation(fill ?? context.tintInk),
        semanticsLabel: label,
        semanticsValue: valueLabel ?? '${(target * 100).round()}%',
      ),
    );
  }
}
