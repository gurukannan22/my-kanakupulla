import 'package:flutter/widgets.dart';

import '../theme.dart';

/// How far a row's content sits from its own edge: a little on the open page,
/// more inside an outlined card.
class RowInset extends InheritedWidget {
  const RowInset({super.key, required this.value, required super.child});
  final double value;

  static double of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<RowInset>()?.value ?? K.rowPad;

  @override
  bool updateShouldNotify(RowInset old) => old.value != value;
}
