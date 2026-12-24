import 'package:flutter/material.dart';

import '../theme.dart';
import 'adaptive_pair.dart';
import 'glass_press.dart';
import 'money_label.dart';
import 'page_tint.dart';

/// One account on its own colour, with its balance at the right end and an
/// optional quiet strip below.
class ColorStrip extends StatelessWidget {
  const ColorStrip({
    super.key,
    required this.color,
    required this.leading,
    required this.title,
    required this.onTap,
    this.subtitle,
    this.amount,
    this.foot,
  });
  final Color color;
  final Widget leading;
  final String title;
  final String? subtitle, amount;
  final VoidCallback onTap;
  final Widget? foot;

  @override
  Widget build(BuildContext context) {
    final row = GlassPress(
      haptic: true,
      onTap: onTap,
      child: Material(
        color: deepTint(color),
        borderRadius: foot == null ? BorderRadius.circular(K.rSm) : null,
        clipBehavior: Clip.antiAlias,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.fromLTRB(14, K.s2, K.s4, K.s2),
          child: Row(
            children: [
              leading,
              const SizedBox(width: 14),
              Expanded(
                child: AdaptivePair(
                  primary: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(title, style: K.title.copyWith(color: K.onTint)),
                      if (subtitle?.isNotEmpty ?? false)
                        Text(
                          subtitle!,
                          style: K.small.copyWith(color: K.onTintMuted),
                        ),
                    ],
                  ),
                  secondary: amount == null
                      ? const SizedBox.shrink()
                      : MoneyLabel(
                          amount!,
                          style: K.amount.copyWith(color: K.onTint),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (foot == null) return row;
    return Material(
      color: K.canvas,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(K.rSm),
        side: BorderSide(color: K.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [row, foot!],
      ),
    );
  }
}
