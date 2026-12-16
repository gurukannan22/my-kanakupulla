import 'package:flutter/material.dart';

import '../theme.dart';
import 'eyebrow.dart';
import 'k_card.dart';

/// Card of menu rows with an eyebrow above it, or a custom [header].
class MenuGroup extends StatelessWidget {
  const MenuGroup({
    super.key,
    required this.title,
    required this.children,
    this.header,
    this.borderColor = Colors.transparent,
    this.radius = K.radius,
  });
  final String title;

  /// Replaces the eyebrow, for screens with their own section headings.
  final Widget? header;
  final List<Widget> children;
  final Color borderColor;
  final double radius;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      header ??
          Padding(
            padding: const EdgeInsets.only(left: 4, bottom: 9),
            child: Eyebrow(title),
          ),
      KCard(
        padding: EdgeInsets.zero,
        borderColor: borderColor,
        radius: radius,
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
