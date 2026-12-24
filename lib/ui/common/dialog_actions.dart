import 'package:flutter/material.dart';

import '../theme.dart';

/// A dialog's buttons side by side at full width: a soft one to go back,
/// then the filled one that acts. They stack when the text is large.
class DialogActions extends StatelessWidget {
  const DialogActions({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final stacked = MediaQuery.textScalerOf(context).scale(16) > 22;
    return TextButtonTheme(
      data: TextButtonThemeData(
        style: TextButton.styleFrom(
          backgroundColor: K.soft,
          foregroundColor: K.text,
          textStyle: K.title,
          minimumSize: const Size(48, 50),
          padding: const EdgeInsets.symmetric(horizontal: K.s2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(K.rSm),
          ),
        ),
      ),
      child: stacked
          ? Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, child) in children.reversed.indexed) ...[
                  if (i > 0) const SizedBox(height: K.s2),
                  child,
                ],
              ],
            )
          : Row(
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0) const SizedBox(width: K.s2),
                  Expanded(child: child),
                ],
              ],
            ),
    );
  }
}
