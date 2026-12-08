import 'package:flutter/material.dart';

import 'eyebrow.dart';
import 'k_card.dart';

/// Card of menu rows with an eyebrow above it.
class MenuGroup extends StatelessWidget {
  const MenuGroup({
    super.key,
    required this.title,
    required this.children,
    this.borderColor = Colors.transparent,
  });
  final String title;
  final List<Widget> children;
  final Color borderColor;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Padding(
        padding: const EdgeInsets.only(left: 4, bottom: 9),
        child: Eyebrow(title),
      ),
      KCard(
        padding: EdgeInsets.zero,
        borderColor: borderColor,
        child: Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const Divider(height: 1, indent: 63),
              children[i],
            ],
          ],
        ),
      ),
    ],
  );
}
