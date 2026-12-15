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
  jpy('JPY', digits: 0);

  const ForeignCurrency(this.code, {this.digits = 2});
  final String code;
  final int digits;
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
