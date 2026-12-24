import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../common/page_tint.dart';
import '../../../domain/amount_calculator.dart';
import '../../theme.dart';
import '../../common/control_animation.dart';
import '../../common/press_scale.dart';

/// Calculator dialog for entering an amount. Returns paise, or null on cancel.
Future<int?> showAmountCalculator(BuildContext context, int initialPaise) =>
    showSnappyDialog<int>(
      context: context,
      builder: (_) => _CalculatorDialog(initialPaise: initialPaise),
    );

class _CalculatorDialog extends StatefulWidget {
  const _CalculatorDialog({required this.initialPaise});
  final int initialPaise;

  @override
  State<_CalculatorDialog> createState() => _CalculatorDialogState();
}

class _CalculatorDialogState extends State<_CalculatorDialog> {
  final _calc = AmountCalculator();

  static const _rows = [
    ['7', '8', '9', '÷'],
    ['4', '5', '6', '×'],
    ['1', '2', '3', '−'],
    ['.', '0', '=', '+'],
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialPaise > 0) _calc.setAmount(widget.initialPaise);
  }

  void _press(String key) {
    HapticFeedback.selectionClick();
    setState(() => _calc.press(key));
  }

  void _insert() {
    if (!_calc.finish()) {
      setState(() {});
      return;
    }
    if (_calc.input.isEmpty) {
      Navigator.of(context).pop(0);
      return;
    }
    final paise = _calc.amountPaise;
    if (paise == null) {
      setState(() => _calc.error = 'Enter an amount greater than zero');
      return;
    }
    Navigator.of(context).pop(paise);
  }

  Widget _key(String key) {
    final label = switch (key) {
      '÷' => 'Divide',
      '×' => 'Multiply',
      '−' => 'Subtract',
      '+' => 'Add',
      '=' => 'Calculate',
      '.' => 'Decimal point',
      _ => key,
    };
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Material(
            color: K.keypad,
            borderRadius: BorderRadius.circular(K.rXs),
            child: PressInk(
              borderRadius: BorderRadius.circular(K.rXs),
              onTap: () => _press(key),
              child: SizedBox(
                height: 58,
                child: Center(
                  child: Text(
                    key,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w300,
                      color: K.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final input = _calc.input.isEmpty ? '0' : _calc.input;
    final display = _calc.pending == null ? input : '$input ${_calc.pending}';
    return Dialog(
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(K.rXl)),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 18, 12, 14),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        display,
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w400,
                          color: context.tintInk,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete digit',
                    icon: Icon(Icons.backspace, color: context.tintInk),
                    onPressed: () => _press('⌫'),
                  ),
                ],
              ),
            ),
            if (_calc.error case final error?)
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 10),
                child: Text(
                  error,
                  style: K.small.copyWith(color: K.destructive),
                ),
              ),
            Divider(height: 1, color: K.divider),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Column(
                children: [
                  for (final row in _rows)
                    Row(children: [for (final key in row) _key(key)]),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Row(
                children: [
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: K.muted),
                    onPressed: () => _press('AC'),
                    child: const Text('Clear'),
                  ),
                  const Spacer(),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: context.tintInk,
                    ),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: context.tintInk,
                    ),
                    onPressed: _insert,
                    child: const Text('Insert'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
