import 'package:flutter/material.dart';

import '../theme.dart';
import 'control_animation.dart';

/// A rupee figure that runs to its new value when [paise] changes, so a saved
/// record is seen to move the total. It opens on the real figure, never on
/// zero, and screen readers only hear the final amount.
class AnimatedMoney extends StatelessWidget {
  const AnimatedMoney(
    this.paise, {
    super.key,
    this.style,
    this.format = money,
    this.fit = true,
    this.textAlign,
  });
  final int paise;
  final TextStyle? style;
  final String Function(int paise) format;

  /// Shrinks a long figure to fit instead of cutting it off.
  final bool fit;
  final TextAlign? textAlign;

  @override
  Widget build(BuildContext context) {
    final target = format(paise);
    final figure = SpringValue(
      // Relative distance: the spring's tolerance is far below one paisa.
      value: paise.toDouble(),
      from: paise.toDouble(),
      spring: countSpring,
      builder: (context, v, _) {
        final now = v.round();
        return Text(
          (now - paise).abs() < 50 ? target : format(now ~/ 100 * 100),
          semanticsLabel: target,
          maxLines: 1,
          textAlign: textAlign,
          style: style ?? K.amount,
        );
      },
    );
    if (!fit) return figure;
    return FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: figure,
    );
  }
}
