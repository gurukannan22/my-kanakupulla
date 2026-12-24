/// An amount as a statement prints it. [sign] is null when nothing beside the
/// number says which way the money went; [marked] is true for Dr and Cr.
typedef StatementMoney = ({int paise, int? sign, bool marked});

const _months = {
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

const _monthName =
    r'(jan(?:uary)?|feb(?:ruary)?|mar(?:ch)?|apr(?:il)?|may|june?|july?|'
    r'aug(?:ust)?|sept?(?:ember)?|oct(?:ober)?|nov(?:ember)?|dec(?:ember)?)';
const _time =
    r"(?:[\sT,|]+\d{1,2}:\d{2}(?::\d{2}(?:\.\d+)?)?(?:\s*[ap]\.?m\.?)?Z?)?$";
final _iso = RegExp(r'^(\d{4})[-/.](\d{1,2})[-/.](\d{1,2})' + _time);
final _dayFirst = RegExp(
  r'^(\d{1,2})[-/.](\d{1,2})[-/.](\d{4}|\d{2})' + _time,
  caseSensitive: false,
);
final _named = RegExp(
  r"^(\d{1,2})[\s\-/.]*" + _monthName + r"[\s\-/.,']*(\d{4}|\d{2})" + _time,
  caseSensitive: false,
);
final _monthFirst = RegExp(
  r'^' + _monthName + r'\s+(\d{1,2}),?\s+(\d{4})' + _time,
  caseSensitive: false,
);

/// A statement's date, day first as Indian banks print it. Null when [raw] is
/// anything else, including a day that does not exist.
DateTime? parseStatementDate(String raw) {
  final text = raw.trim();
  DateTime? build(String year, int month, String day) {
    final y = int.parse(year) + (year.length == 2 ? 2000 : 0);
    final date = DateTime(y, month, int.parse(day));
    return date.month == month && date.day == int.parse(day) && y >= 1990
        ? date
        : null;
  }

  var m = _iso.firstMatch(text);
  if (m != null) return build(m[1]!, int.parse(m[2]!), m[3]!);
  m = _dayFirst.firstMatch(text);
  if (m != null) return build(m[3]!, int.parse(m[2]!), m[1]!);
  int month(String name) => _months[name.substring(0, 3).toLowerCase()]!;
  m = _named.firstMatch(text);
  if (m != null) return build(m[3]!, month(m[2]!), m[1]!);
  m = _monthFirst.firstMatch(text);
  return m == null ? null : build(m[3]!, month(m[1]!), m[2]!);
}

/// The start of a date whose year is on the next line, as in SBI's PDFs.
bool isDateWithoutYear(String raw) => RegExp(
  r'^\d{1,2}[\s\-/]*' + _monthName + r'[\s\-/,]*$',
  caseSensitive: false,
).hasMatch(raw.trim());

final _number = RegExp(
  r'^(?:\d+|\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})*,\d{3})(?:\.(\d+))?$',
);
final _suffix = RegExp(r'\s*\(?\s*(cr|dr|c|d)\s*\.?\)?$', caseSensitive: false);
// HDFC's card PDFs print the rupee sign as a letter C.
final _currency = RegExp(
  r'^(?:₹|inr|rs\.?|c(?=\s*\d))\s*',
  caseSensitive: false,
);

/// Reads `1,23,456.78`, `₹ 500`, `-20.00`, `(20.00)`, `500.00 Cr` and
/// `500.00(Dr)`. Null when [raw] is not one clear amount.
StatementMoney? parseStatementMoney(String raw) {
  var text = raw.replaceAll('\u00a0', ' ').replaceAll('−', '-').trim();
  int? sign;
  var marked = false;
  final suffix = _suffix.firstMatch(text);
  if (suffix != null && suffix.start > 0) {
    sign = suffix[1]!.toLowerCase().startsWith('c') ? 1 : -1;
    marked = true;
    text = text.substring(0, suffix.start).trim();
  } else if (text.startsWith('(') && text.endsWith(')')) {
    sign = -1;
    text = text.substring(1, text.length - 1).trim();
  }
  // A sign can stand on either side of the currency.
  for (var i = 0; i < 2; i++) {
    text = text.replaceFirst(_currency, '');
    if (text.startsWith('+') || text.startsWith('-')) {
      if (sign != null && !marked) return null;
      // "-500.00 Dr" says the same thing twice; "-500.00 Cr" says two.
      final own = text.startsWith('-') ? -1 : 1;
      if (marked && own != sign) return null;
      sign = own;
      text = text.substring(1).trim();
    }
  }
  final m = _number.firstMatch(text);
  if (m == null) return null;
  final decimals = (m[1] ?? '').replaceFirst(RegExp(r'0+$'), '');
  final whole = text.split('.').first.replaceAll(',', '');
  if (decimals.length > 2 || whole.length > 10) return null;
  return (
    paise: int.parse(whole) * 100 + int.parse(decimals.padRight(2, '0')),
    sign: sign,
    marked: marked,
  );
}

/// 1 for Cr, -1 for Dr, null for anything else.
int? parseMarker(String raw) =>
    switch (raw.trim().toLowerCase().replaceAll(RegExp(r'[.()]'), '')) {
      'c' || 'cr' || 'credit' => 1,
      'd' || 'dr' || 'debit' => -1,
      _ => null,
    };

/// What a column holds, by its name.
enum StatementRole {
  valueDate,
  date,
  reference,
  marker,
  description,
  moneyOut,
  moneyIn,
  balance,
  amount;

  bool get isMoney =>
      this == moneyOut || this == moneyIn || this == balance || this == amount;
}

// The first match wins. HDFC: Date, Narration, Chq./Ref.No., Value Dt,
// Withdrawal Amt., Deposit Amt., Closing Balance. SBI: Txn Date, Value Date,
// Description, Ref No./Cheque No., Debit, Credit, Balance. Kotak: Transaction
// Date, Description, Chq / Ref No., Amount, Dr / Cr, Balance, Dr / Cr. ICICI:
// Value Date, Transaction Date, Cheque Number, Transaction Remarks, Withdrawal
// Amount (INR), Deposit Amount (INR), Balance (INR). Axis: Tran Date, CHQNO,
// PARTICULARS, DR, CR, BAL.
final _roles = [
  (StatementRole.valueDate, RegExp(r'^value(date|dt|dat)$')),
  (
    StatementRole.date,
    RegExp(
      r'^(txn|tran|trans|transaction|posting|post|posted|entry|booking)?(date|dt)(and)?(time)?$|^dateoftransaction$',
    ),
  ),
  (StatementRole.reference, RegExp(r'^(chq|cheque|ref|utr|rrn|transactionid)')),
  (
    StatementRole.marker,
    RegExp(
      r'^(drcr|crdr|debitcredit|creditdebit|withdrawaldrdepositcr|type|transactiontype|txntype)(inr|rs|amount)?$|amountsign$',
    ),
  ),
  (
    StatementRole.description,
    RegExp(
      r'narration|particular|description|remark|detail|narrative|^transactions?$',
    ),
  ),
  (StatementRole.moneyOut, RegExp(r'^(withdrawal|debit|dr|paidout|moneyout)')),
  (StatementRole.moneyIn, RegExp(r'^(deposit|credit|cr|paidin|moneyin)')),
  (StatementRole.balance, RegExp(r'balance|^bal$')),
  (
    StatementRole.amount,
    RegExp(r'^(amount|amt|txnamount|transactionamount|billingamount)'),
  ),
];

StatementRole? roleOfColumn(String name) {
  final key = name.toLowerCase().replaceAll(RegExp('[^a-z0-9]'), '');
  if (key.isEmpty || key.length > 40) return null;
  for (final (role, pattern) in _roles) {
    if (pattern.hasMatch(key)) return role;
  }
  return null;
}

/// Whether [roles] can make a table: a date, what it was, and an amount.
bool isStatementHeader(Iterable<StatementRole?> roles) {
  final found = roles.toSet();
  return (found.contains(StatementRole.date) ||
          found.contains(StatementRole.valueDate)) &&
      found.contains(StatementRole.description) &&
      (found.contains(StatementRole.moneyOut) ||
          found.contains(StatementRole.moneyIn) ||
          found.contains(StatementRole.amount) ||
          found.contains(StatementRole.marker));
}

/// Words that only totals, opening balances and notes use.
final statementSummary = RegExp(
  r'\btotal|summary|balance|\bb/f\b|\bc/f\b|brought|carried|\bcount\b|limit|'
  r'end of statement|\bdues?\b',
  caseSensitive: false,
);
