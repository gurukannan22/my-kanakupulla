import 'package:flutter/material.dart';

import '../../common/category_circle.dart';
import '../../common/press_scale.dart';
import '../../theme.dart';

/// The category, title and amount in the middle of the coloured top.
class RecordHeader extends StatelessWidget {
  const RecordHeader({
    super.key,
    required this.category,
    required this.heading,
    required this.amount,
    required this.onTap,
    this.icon,
    this.route,
    this.arrow,
    this.foreign,
  });
  final String category, heading, amount;
  final IconData? icon, arrow;
  final String? route, foreign;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      if (icon == null)
        CategoryCircle(category, size: 58)
      else
        CircleAvatar(
          radius: 29,
          backgroundColor: K.onTintFill,
          child: Icon(icon, color: K.onTint, size: 30),
        ),
      const SizedBox(height: K.s2),
      Text(
        heading,
        textAlign: TextAlign.center,
        style: K.title.copyWith(color: K.onTint),
      ),
      if (route != null)
        Text(route!, textAlign: TextAlign.center, style: K.headerNote),
      PressInk(
        borderRadius: BorderRadius.circular(K.rSm),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.s3),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (arrow != null) ...[
                  Icon(arrow, size: 34, color: K.onTint),
                  const SizedBox(width: K.s1),
                ],
                Text(
                  arrow == null
                      ? amount
                      : amount.replaceFirst(RegExp('^[−+]'), ''),
                  semanticsLabel: amount,
                  style: K.heroAmount,
                ),
              ],
            ),
          ),
        ),
      ),
      if (foreign != null) Text(foreign!, style: K.headerNote),
    ],
  );
}
