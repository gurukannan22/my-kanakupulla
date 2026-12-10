import 'package:flutter/material.dart';

import '../theme.dart';
import 'control_animation.dart';

class KProgress extends StatelessWidget {
  const KProgress(this.value, {super.key, this.track, this.fill});
  final double value;
  final Color? track;
  final Color? fill;

  @override
  Widget build(BuildContext context) {
    final target = value.clamp(0.0, 1.0);
    final reduced = MediaQuery.disableAnimationsOf(context);
    if (reduced) {
      return ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
          value: target,
          minHeight: 5,
          backgroundColor: track ?? K.track,
          valueColor: AlwaysStoppedAnimation(fill ?? K.positive),
          semanticsValue: '${(target * 100).round()}%',
        ),
      );
    }
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: target),
      duration: kMeterDuration,
      curve: kSnapCurve,
      builder: (context, animatedValue, _) => ClipRRect(
        borderRadius: BorderRadius.circular(3),
        child: LinearProgressIndicator(
          value: animatedValue,
          minHeight: 5,
          backgroundColor: track ?? K.track,
          valueColor: AlwaysStoppedAnimation(fill ?? K.positive),
          semanticsValue: '${(target * 100).round()}%',
        ),
      ),
    );
  }
}
