import 'package:flutter/material.dart';

import '../theme.dart';

/// Keep a rupee figure whole when the parent cannot fit every digit at its
/// preferred size. The full text remains available to accessibility tools.
class MoneyLabel extends StatelessWidget {
  const MoneyLabel(this.amount, {super.key, this.style});
  final String amount;
  final TextStyle? style;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Text(amount, style: style ?? K.amount),
  );
}
