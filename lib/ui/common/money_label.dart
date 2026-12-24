import 'package:flutter/material.dart';

import '../theme.dart';

/// Keep a rupee figure whole when the parent cannot fit every digit at its
/// preferred size. The full text remains available to accessibility tools.
class MoneyLabel extends StatelessWidget {
  const MoneyLabel(this.amount, {super.key, this.style, this.semanticsLabel});
  final String amount;
  final TextStyle? style;

  /// Read out in place of [amount], such as when an arrow shows its sign.
  final String? semanticsLabel;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(
      amount,
      semanticsLabel: semanticsLabel,
      style: style ?? K.amount,
    ),
  );
}
