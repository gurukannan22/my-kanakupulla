import 'package:flutter/material.dart';

import 'ledger_icons.dart';

/// A category's white icon on its own colour.
class CategoryCircle extends StatelessWidget {
  const CategoryCircle(this.category, {super.key, this.icon, this.size = 42});
  final String category;

  /// Takes the category icon's place.
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: size / 2,
    backgroundColor: solidTone(categoryTone(category)),
    child: Icon(
      icon ?? categoryIcon(category),
      color: Colors.white,
      size: size * .52,
    ),
  );
}
