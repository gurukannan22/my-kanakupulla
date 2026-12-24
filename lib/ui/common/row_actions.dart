import 'package:flutter/material.dart';

import '../theme.dart';
import 'page_tint.dart';

/// Small buttons under a row. The first one is filled when it needs doing.
class RowActions extends StatelessWidget {
  const RowActions({super.key, required this.children, this.strong = false});
  final List<Widget> children;
  final bool strong;

  @override
  Widget build(BuildContext context) {
    ButtonStyle style(bool filled) => TextButton.styleFrom(
      backgroundColor: filled ? context.tint : K.soft,
      foregroundColor: filled ? K.onTint : K.text,
      textStyle: K.small.copyWith(fontWeight: FontWeight.w600),
      padding: const EdgeInsets.symmetric(horizontal: K.s3),
      minimumSize: const Size(48, 40),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(K.s3)),
    );
    return Wrap(
      spacing: K.s2,
      children: [
        for (final (i, child) in children.indexed)
          TextButtonTheme(
            data: TextButtonThemeData(style: style(strong && i == 0)),
            child: child,
          ),
      ],
    );
  }
}
