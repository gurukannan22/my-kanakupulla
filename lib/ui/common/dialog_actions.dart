import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// The width of every dialog, or as much of it as the screen has.
const kDialogWidth = 400.0;

/// A dialog's buttons side by side at full width: a soft one to go back,
/// then the filled one that acts. They stack, the filled one first, when the
/// text is large or a label needs more than its share of the width.
class DialogActions extends StatelessWidget {
  const DialogActions({super.key, required this.children});
  final List<Widget> children;

  static const _padding = EdgeInsets.symmetric(horizontal: K.s2);

  /// Keeps a label that still wraps in the middle of its button.
  static Widget _centred(
    BuildContext context,
    Set<WidgetState> states,
    Widget? child,
  ) => DefaultTextStyle.merge(
    textAlign: TextAlign.center,
    child: child ?? const SizedBox.shrink(),
  );

  bool _fits(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    if (scaler.scale(16) > 22) return false;
    // A dialog sizes itself by its content, so its width can't be asked for
    // here. Its insets and padding are the ones in the theme.
    final width =
        math.min(MediaQuery.sizeOf(context).width - 40, kDialogWidth) - 48;
    final each =
        (width - K.s2 * (children.length - 1)) / children.length -
        _padding.horizontal;
    for (final button in children) {
      final label = button is ButtonStyleButton ? button.child : null;
      if (label is! Text || label.data == null) continue;
      final painter = TextPainter(
        text: TextSpan(text: label.data, style: K.title),
        textDirection: Directionality.of(context),
        textScaler: scaler,
        maxLines: 1,
      )..layout();
      final needed = painter.width;
      painter.dispose();
      if (needed > each) return false;
    }
    return true;
  }

  @override
  Widget build(BuildContext context) => TextButtonTheme(
    data: TextButtonThemeData(
      style: TextButton.styleFrom(
        backgroundColor: K.soft,
        foregroundColor: K.text,
        textStyle: K.title,
        minimumSize: const Size(48, 50),
        padding: _padding,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(K.rSm),
        ),
        foregroundBuilder: _centred,
      ),
    ),
    child: FilledButtonTheme(
      data: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          textStyle: K.title,
          minimumSize: const Size(48, 50),
          padding: _padding,
          foregroundBuilder: _centred,
        ).merge(FilledButtonTheme.of(context).style),
      ),
      child: _fits(context)
          ? Row(
              children: [
                for (final (i, child) in children.indexed) ...[
                  if (i > 0) const SizedBox(width: K.s2),
                  Expanded(child: child),
                ],
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final (i, child) in children.reversed.indexed) ...[
                  if (i > 0) const SizedBox(height: K.s2),
                  child,
                ],
              ],
            ),
    ),
  );
}
