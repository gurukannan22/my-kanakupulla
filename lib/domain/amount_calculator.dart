/// A handheld-style calculator. Operations apply in entry order and round
/// to the nearest paisa. Negative intermediate results can be corrected.
class AmountCalculator {
  String input = '';
  String? error;
  String? _operator;
  int? _left;
  bool _replace = false;

  String? get pending => _operator;
  int? get amountPaise {
    final value = _read();
    return value != null && value > 0 ? value : null;
  }

  void setAmount(int paise) {
    press('AC');
    if (paise <= 0 || paise > 99999999999) return;
    final fraction = (paise % 100).toString().padLeft(2, '0');
    input = '${paise ~/ 100}.$fraction';
    _replace = true;
  }

  int? _read() {
    if (input.isEmpty) return null;
    final parts = input.replaceFirst('-', '').split('.');
    final whole = int.tryParse(parts.first);
    if (whole == null) return null;
    final fraction = parts.length == 1
        ? 0
        : int.parse(parts.last.padRight(2, '0'));
    final amount = whole * 100 + fraction;
    return input.startsWith('-') ? -amount : amount;
  }

  void press(String key) {
    error = null;
    switch (key) {
      case 'AC':
        input = '';
        _left = null;
        _operator = null;
        _replace = false;
      case '⌫':
        if ((!_replace || _operator == null) && input.isNotEmpty) {
          _replace = false;
          input = input.substring(0, input.length - 1);
          if (input == '-') input = '';
        }
      case '=':
        finish();
      case '+' || '−' || '×' || '÷':
        if (_read() == null) return;
        if (_operator != null && !_replace && !finish()) return;
        _left = _read();
        _operator = key;
        _replace = true;
      default:
        if (_replace) {
          input = '';
          _replace = false;
        }
        if (key == '.') {
          if (!input.contains('.')) input = input.isEmpty ? '0.' : '$input.';
          return;
        }
        if (!RegExp(r'^\d$').hasMatch(key)) return;
        final parts = input.split('.');
        if (parts.length == 2 && parts.last.length >= 2) return;
        if (parts.length == 1 && parts.first.length >= 9) return;
        input = input == '0' ? key : '$input$key';
    }
  }

  bool finish() {
    error = null;
    if (_operator == null) return true;
    final right = _read();
    if (right == null || _replace) {
      error = 'Enter the second amount';
      return false;
    }
    if (_operator == '÷' && right == 0) {
      error = 'Cannot divide by zero';
      return false;
    }
    final left = BigInt.from(_left!);
    final rhs = BigInt.from(right);
    final hundred = BigInt.from(100);
    final result = switch (_operator) {
      '+' => left + rhs,
      '−' => left - rhs,
      '×' => _round(left * rhs, hundred),
      _ => _round(left * hundred, rhs),
    };
    if (result.abs() > BigInt.from(99999999999)) {
      error = 'Amount is too large';
      return false;
    }
    final value = result.toInt();
    final units = value.abs();
    final fraction = units % 100;
    input =
        '${value < 0 ? '-' : ''}${units ~/ 100}'
        '${fraction == 0 ? '' : '.${fraction.toString().padLeft(2, '0')}'}';
    _operator = null;
    _left = null;
    _replace = true;
    return true;
  }

  BigInt _round(BigInt numerator, BigInt denominator) {
    final quotient =
        (numerator.abs() + denominator.abs() ~/ BigInt.two) ~/
        denominator.abs();
    return numerator.isNegative == denominator.isNegative
        ? quotient
        : -quotient;
  }
}
