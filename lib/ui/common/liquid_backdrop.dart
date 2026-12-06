import 'package:flutter/material.dart';

import '../theme.dart';

/// A quiet grouped background. Content, rather than background gradients,
/// provides the hierarchy; only floating navigation needs live glass.
class LiquidBackdrop extends StatelessWidget {
  const LiquidBackdrop({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(color: K.canvas, child: child);
}
