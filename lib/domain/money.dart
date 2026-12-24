final _amountPattern = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$');

/// Parses "1,250.5" into paise. When allowed, zero is returned as 0.
int? parseRupees(String input, {bool allowZero = false}) {
  if (input.contains(',') &&
      !RegExp(
        r'^(?:\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})*,\d{3})(?:\.\d{1,2})?$',
      ).hasMatch(input.trim())) {
    return null;
  }
  final m = _amountPattern.firstMatch(input.replaceAll(',', '').trim());
  if (m == null) return null;
  final paise =
      int.parse(m.group(1)!) * 100 +
      int.parse((m.group(2) ?? '0').padRight(2, '0'));
  return paise > 0 || allowZero ? paise : null;
}

/// Paise as text for an amount field: `1200` or `1200.50`.
String editableRupees(int paise) {
  final rupees = paise ~/ 100;
  final rem = paise % 100;
  return rem == 0 ? '$rupees' : '$rupees.${rem.toString().padLeft(2, '0')}';
}

/// Groups whole-rupee digits without changing their value or leading zeroes.
String groupIndianDigits(String digits) {
  final last = digits.length > 3 ? digits.substring(digits.length - 3) : digits;
  var prefix = digits.length > 3 ? digits.substring(0, digits.length - 3) : '';
  final groups = <String>[];
  while (prefix.length > 2) {
    groups.insert(0, prefix.substring(prefix.length - 2));
    prefix = prefix.substring(0, prefix.length - 2);
  }
  if (prefix.isNotEmpty) groups.insert(0, prefix);
  return groups.isEmpty ? last : '${groups.join(',')},$last';
}

/// Formats signed paise in the Indian numbering system, e.g. ₹1,48,200.50.
String money(int paise, {bool showPaise = false, bool signed = false}) {
  final negative = paise < 0;
  final digits = (paise.abs() ~/ 100).toString();
  final fraction = paise.abs() % 100;
  final sign = negative ? '−' : (signed && paise > 0 ? '+' : '');
  final paiseText = showPaise || fraction != 0
      ? '.${fraction.toString().padLeft(2, '0')}'
      : '';
  return '$sign₹${groupIndianDigits(digits)}$paiseText';
}

/// Spells out a nonnegative INR amount using crore and lakh.
String rupeesInWords(int amountPaise) {
  final rupees = amountPaise ~/ 100;
  final paise = amountPaise % 100;
  final words = '${_indianNumber(rupees)} ${rupees == 1 ? 'rupee' : 'rupees'}';
  return paise == 0
      ? words
      : '$words and ${_indianNumber(paise)} ${paise == 1 ? 'paisa' : 'paise'}';
}

/// Words for a typed INR amount, capitalised, or null when the text is not an
/// amount. Empty text and zero-only input are handled like [parseRupees].
String? amountWordsFor(String input) {
  final text = input.trim();
  if (text.isEmpty) return null;
  final paise = parseRupees(
    text.endsWith('.') ? '${text}0' : text,
    allowZero: true,
  );
  if (paise == null) return null;
  final words = rupeesInWords(paise);
  return '${words[0].toUpperCase()}${words.substring(1)}';
}

const _smallNumbers = [
  'zero',
  'one',
  'two',
  'three',
  'four',
  'five',
  'six',
  'seven',
  'eight',
  'nine',
  'ten',
  'eleven',
  'twelve',
  'thirteen',
  'fourteen',
  'fifteen',
  'sixteen',
  'seventeen',
  'eighteen',
  'nineteen',
];
const _tens = [
  '',
  '',
  'twenty',
  'thirty',
  'forty',
  'fifty',
  'sixty',
  'seventy',
  'eighty',
  'ninety',
];

String _indianNumber(int value) {
  if (value < 20) return _smallNumbers[value];
  if (value < 100) {
    final units = value % 10;
    return '${_tens[value ~/ 10]}${units == 0 ? '' : '-${_smallNumbers[units]}'}';
  }
  for (final (divisor, name) in const [
    (10000000, 'crore'),
    (100000, 'lakh'),
    (1000, 'thousand'),
    (100, 'hundred'),
  ]) {
    if (value < divisor) continue;
    final rest = value % divisor;
    final prefix = '${_indianNumber(value ~/ divisor)} $name';
    return rest == 0 ? prefix : '$prefix ${_indianNumber(rest)}';
  }
  throw StateError('Invalid amount: $value');
}

enum ForeignCurrency {
  usd('USD'),
  eur('EUR'),
  gbp('GBP'),
  aed('AED'),
  sgd('SGD'),
  aud('AUD'),
  cad('CAD'),
  thb('THB'),
  myr('MYR'),
  lkr('LKR'),
  chf('CHF'),
  jpy('JPY', digits: 0),
  idr('IDR', digits: 0),
  vnd('VND', digits: 0);

  const ForeignCurrency(this.code, {this.digits = 2});
  final String code;
  final int digits;
}

/// Supported ISO currency codes for Split lists (`INR` plus all foreign travel currencies).
List<String> get supportedCurrencyCodes => [
  'INR',
  for (final c in ForeignCurrency.values) c.code,
];

int currencyMinorDigits(String code) {
  final upper = code.toUpperCase();
  if (upper == 'INR') return 2;
  return ForeignCurrency.values
          .where((c) => c.code == upper)
          .firstOrNull
          ?.digits ??
      2;
}

/// Converts [originalMinor] in [currencyCode] to INR paise using integer
/// [rateToInrMicros] (micro-rupees per 1 unit of [currencyCode], e.g. 2.45 -> 2,450,000).
int convertToInrPaise({
  required int originalMinor,
  required String currencyCode,
  required int rateToInrMicros,
}) {
  if (currencyCode.toUpperCase() == 'INR') return originalMinor;
  if (rateToInrMicros <= 0) {
    throw ArgumentError('Exchange rate must be positive.');
  }
  final digits = currencyMinorDigits(currencyCode);
  final scale = BigInt.from(10).pow(digits) * BigInt.from(10000);
  final scaled = BigInt.from(originalMinor) * BigInt.from(rateToInrMicros);
  if (scaled >= BigInt.zero) {
    return ((scaled + (scale ~/ BigInt.two)) ~/ scale).toInt();
  }
  return -(((-scaled) + (scale ~/ BigInt.two)) ~/ scale).toInt();
}

/// Parses a decimal exchange rate (e.g. `"2.45"` or `"84.125"`) into micros (`1e-6`).
int? parseExchangeRateMicros(String input) {
  final text = input.trim();
  final match = RegExp(r'^(\d{1,6})(?:\.(\d{1,6}))?$').firstMatch(text);
  if (match == null) return null;
  final whole = int.parse(match.group(1)!);
  final frac = int.parse((match.group(2) ?? '').padRight(6, '0'));
  final micros = whole * 1000000 + frac;
  return micros > 0 ? micros : null;
}

String formatExchangeRateMicros(int micros) {
  final whole = micros ~/ 1000000;
  final frac = micros % 1000000;
  if (frac == 0) return '$whole';
  final trimmed = frac
      .toString()
      .padLeft(6, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return '$whole.$trimmed';
}

String formatCurrencyMinor(String code, int minorUnits) {
  final upper = code.toUpperCase();
  if (upper == 'INR') return money(minorUnits);
  final digits = currencyMinorDigits(upper);
  final neg = minorUnits < 0;
  final abs = minorUnits.abs();
  final prefix = neg ? '-$upper ' : '$upper ';
  if (digits == 0) return '$prefix$abs';
  final divisor = _pow10(digits);
  final whole = abs ~/ divisor;
  final frac = (abs % divisor).toString().padLeft(digits, '0');
  return '$prefix$whole.$frac';
}

int _pow10(int exp) {
  var result = 1;
  for (var i = 0; i < exp; i++) {
    result *= 10;
  }
  return result;
}

class ForeignAmount {
  const ForeignAmount(this.currency, this.minorUnits);

  final ForeignCurrency currency;
  final int minorUnits;

  static ForeignAmount? parse(ForeignCurrency currency, String input) {
    final text = input.trim();
    if (currency.digits == 0 && text.contains('.')) return null;
    final paise = parseRupees(text);
    if (paise == null) return null;
    return ForeignAmount(currency, currency.digits == 0 ? paise ~/ 100 : paise);
  }

  static ForeignAmount? restore(Object? code, Object? units) {
    final currency = ForeignCurrency.values
        .where((c) => c.code == code)
        .firstOrNull;
    return currency == null || units is! int || units <= 0
        ? null
        : ForeignAmount(currency, units);
  }

  String get display {
    if (currency.digits == 0) return '${currency.code} $minorUnits';
    final fraction = (minorUnits % 100).toString().padLeft(2, '0');
    return '${currency.code} ${minorUnits ~/ 100}.$fraction';
  }
}
