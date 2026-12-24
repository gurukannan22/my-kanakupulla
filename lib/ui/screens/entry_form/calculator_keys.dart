import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../common/glass_press.dart';
import '../../theme.dart';

/// The keypad under the amount. [onPress] gets the keys of `AmountCalculator`.
class CalculatorKeys extends StatelessWidget {
  const CalculatorKeys({super.key, required this.onPress});
  final ValueChanged<String> onPress;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        flex: 9,
        child: Column(
          children: [
            for (final row in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
              ['.', '0', '⌫'],
            ])
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final key in row) Expanded(child: _key(context, key)),
                  ],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(width: K.s1),
      Expanded(
        flex: 2,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: K.soft,
            borderRadius: BorderRadius.circular(K.rSm),
          ),
          child: Column(
            children: [
              for (final key in const ['÷', '×', '−', '+', '='])
                Expanded(child: _key(context, key)),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _key(BuildContext context, String key) {
    final label = switch (key) {
      '⌫' => 'Delete digit',
      '=' => 'Calculate',
      _ => key,
    };
    void press([String? value]) {
      HapticFeedback.selectionClick();
      onPress(value ?? key);
    }

    final clear = key == '⌫';
    final digit = '0123456789.'.contains(key);
    return Semantics(
      button: true,
      label: label,
      hint: clear ? 'Long press to clear' : null,
      onTap: press,
      onLongPress: clear ? () => press('AC') : null,
      excludeSemantics: true,
      child: GlassPress(
        onTap: press,
        onLongPress: clear ? () => press('AC') : null,
        child: Center(
          child: clear
              ? Icon(Icons.backspace_outlined, color: K.text, size: 22)
              : Text(
                  key,
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.4),
                  style: TextStyle(
                    color: digit ? K.text : K.muted,
                    fontSize: digit ? 26 : 22,
                    fontWeight: FontWeight.w500,
                  ),
                ),
        ),
      ),
    );
  }
}
