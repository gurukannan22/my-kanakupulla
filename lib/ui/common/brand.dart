import 'package:flutter/material.dart';

import '../theme.dart';

/// The Kanakupulla mark (three rotated bars) and wordmark.
class Brand extends StatelessWidget {
  const Brand({super.key});
  @override
  Widget build(BuildContext context) {
    Widget bar(double h, Color c) => Container(
      width: 5,
      height: h,
      margin: const EdgeInsets.symmetric(horizontal: 1.2),
      decoration: BoxDecoration(
        color: c,
        borderRadius: BorderRadius.circular(3),
      ),
    );
    return Semantics(
      label: 'Kanakupulla',
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Transform.rotate(
              angle: .26,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  bar(14, K.green),
                  bar(21, const Color(0xff79a26b)),
                  bar(17, const Color(0xffb2c29c)),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Text.rich(
              const TextSpan(
                text: 'kanakupulla',
                children: [
                  TextSpan(
                    text: '.',
                    style: TextStyle(color: Color(0xff92aa70)),
                  ),
                ],
              ),
              style: K.h2.copyWith(
                color: K.green,
                fontWeight: const FontWeight(750),
                letterSpacing: -1,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
