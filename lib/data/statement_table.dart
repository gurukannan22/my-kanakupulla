import '../domain/statement_columns.dart';
import 'statement_values.dart';

/// One read row, before it gets an import key.
typedef StatementEntry = ({
  DateTime date,
  String description,
  int signed,
  String? reference,
});

/// The file has a table, but its column names are new to the app.
class UnknownStatementLayout extends FormatException {
  const UnknownStatementLayout(this.table)
    : super('The columns in this file are not recognised.');
  final UnknownStatement table;
}

const _noRows = FormatException('No supported statement rows found.');
const _unclearPdf = FormatException(
  'Some rows in this file could not be read clearly, so nothing was imported. '
  "Use your bank's Excel or CSV download instead.",
);

final _balanceRow = RegExp(
  r'^(opening|closing)\s+bal|^b/f\b|^c/f\b|^bal(ance)?\s+(b/f|c/f|brought|carried)|'
  r'^(brought|carried)\s+forward',
  caseSensitive: false,
);

/// Finds the table under a bank's address lines and reads its rows. [card] is
/// for a credit card, whose statement lists spending without a sign. [printed]
/// is for a PDF or a scan, whose columns were worked out from the page: there
/// the running balance has to agree, or nothing is read.
({List<StatementEntry> entries, String? note}) readStatementTable(
  List<List<String>> rows, {
  bool card = false,
  bool printed = false,
  StatementColumns? columns,
}) {
  final at = columns ?? _findColumns(rows);
  if (at == null) throw UnknownStatementLayout(_describe(rows));
  final header = at.headerRow < 0 ? null : rows[at.headerRow];

  FormatException unclear(int row, String what) => printed
      ? _unclearPdf
      : FormatException('Check the $what on row ${row + 1}.');

  final found = <_Row>[];
  int? opening;
  var afterSummary = false, leftOut = 0;
  for (var i = at.headerRow + 1; i < rows.length; i++) {
    final row = rows[i];
    String cell(int? column) =>
        column != null && column < row.length ? row[column].trim() : '';
    if (!row.any((c) => c.contains(RegExp(r'[A-Za-z0-9]')))) continue;
    if (header != null && _sameCells(row, header)) continue;

    int? balance() {
      final money = parseStatementMoney(cell(at.balance));
      if (money == null) return null;
      final sign = money.sign ?? parseMarker(cell(at.balanceMarker)) ?? 1;
      return money.paise * sign;
    }

    final date =
        parseStatementDate(cell(at.date)) ??
        parseStatementDate(cell(at.valueDate));
    final description = cell(at.description).replaceAll(RegExp(r'\s+'), ' ');
    if (date == null) {
      final text = row.join(' ');
      if (statementSummary.hasMatch(text)) {
        if (found.isEmpty &&
            RegExp(r'open|b/f|brought', caseSensitive: false).hasMatch(text)) {
          opening = balance() ?? opening;
        }
        afterSummary = true;
      } else if (!afterSummary &&
          [
            at.moneyOut,
            at.moneyIn,
            at.amount,
          ].any((c) => (parseStatementMoney(cell(c))?.paise ?? 0) != 0)) {
        // Money without a date would otherwise be lost without a word.
        throw unclear(i, 'date');
      }
      continue;
    }
    afterSummary = false;
    if (_balanceRow.hasMatch(description)) {
      if (found.isEmpty) opening = balance() ?? opening;
      continue;
    }

    StatementMoney? money(int? column) {
      final text = cell(column);
      if (!text.contains(RegExp(r'\d'))) return null;
      final read = parseStatementMoney(text);
      if (read == null) throw unclear(i, 'amount');
      return read.paise == 0 ? null : read;
    }

    final out = money(at.moneyOut), into = money(at.moneyIn);
    if (out != null && into != null) throw unclear(i, 'amount');
    final one = out == null && into == null ? money(at.amount) : null;
    if (out == null && into == null && one == null) {
      // A balance that moved means an amount was here and got lost.
      final now = balance(), before = found.isEmpty ? null : found.last.balance;
      if (now == null || now != before) {
        final zero = [
          at.moneyOut,
          at.moneyIn,
          at.amount,
        ].any((c) => cell(c).contains('0'));
        if (printed && now != null && !zero) throw unclear(i, 'amount');
        leftOut++;
        if (found.isEmpty) opening = now ?? opening;
      }
      continue;
    }
    final marker = one == null ? null : parseMarker(cell(at.marker));
    if (marker != null && one!.marked && one.sign != marker) {
      throw unclear(i, 'amount');
    }
    found.add(
      _Row(
        row: i,
        date: date,
        description: description,
        paise: (out ?? into ?? one)!.paise,
        sign: out != null
            ? -1
            : into != null
            ? 1
            : marker ?? one!.sign,
        marked: one != null && (marker != null || one.marked),
        single: one != null,
        balance: balance(),
        reference: _usableReference(cell(at.reference)),
      ),
    );
  }
  if (found.isEmpty) throw _noRows;
  _settleSigns(found, opening, card: card, unclear: unclear);

  final checked = _balancesAgree(found, opening);
  if (checked == false && printed) throw _unclearPdf;
  final note = [
    if (checked == false)
      "The balances in this file don't add up. Check each amount.",
    if (checked == null && printed)
      'This file has no running balance to check. Compare each amount.',
    if (leftOut > 0)
      '$leftOut dated ${leftOut == 1 ? 'row' : 'rows'} without an amount left out.',
  ].join(' ');
  return (
    entries: [
      for (final r in found)
        (
          date: r.date,
          description: _describeRow(r),
          signed: r.paise * r.sign!,
          reference: r.reference,
        ),
    ],
    note: note.isEmpty ? null : note,
  );
}

class _Row {
  _Row({
    required this.row,
    required this.date,
    required this.description,
    required this.paise,
    required this.sign,
    required this.marked,
    required this.single,
    required this.balance,
    required this.reference,
  });
  final int row, paise;
  final DateTime date;
  final String description;
  final String? reference;
  final int? balance;
  final bool marked, single;
  int? sign;
}

String _describeRow(_Row row) {
  final reference = row.reference;
  // The payment pop-up looks for a UPI reference in the description.
  final upi =
      reference != null &&
      RegExp(r'^\d{12}$').hasMatch(reference) &&
      !row.description.contains(reference);
  final text = [row.description, if (upi) reference].join(' ').trim();
  return text.isEmpty ? reference ?? 'Bank transaction' : text;
}

/// The part of a reference that names one payment, not "TRANSFER TO 4897".
String? _usableReference(String raw) {
  final text = raw.replaceFirst(RegExp(r'\.0$'), '');
  final found = RegExp(r'[A-Za-z0-9]*\d{6,}[A-Za-z0-9]*').firstMatch(text)?[0];
  if (found == null || RegExp(r'^0+$').hasMatch(found)) return null;
  // HDFC pads a UPI reference with zeros.
  return RegExp(r'^0+\d{12}$').hasMatch(found)
      ? found.substring(found.length - 12)
      : found;
}

bool _sameCells(List<String> a, List<String> b) {
  String key(List<String> row) => row
      .join('|')
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9|]'), '')
      .replaceFirst(RegExp(r'\|+$'), '');
  return key(a) == key(b);
}

StatementColumns? _findColumns(List<List<String>> rows) {
  var best = -1, bestScore = 0;
  for (var i = 0; i < rows.length && i < 80; i++) {
    final roles = [for (final cell in rows[i]) roleOfColumn(cell)];
    if (!isStatementHeader(roles)) continue;
    final score = roles.nonNulls.toSet().length;
    if (score > bestScore) (best, bestScore) = (i, score);
  }
  if (best < 0) return null;

  final roles = [for (final cell in rows[best]) roleOfColumn(cell)];
  int? first(StatementRole role) {
    final index = roles.indexOf(role);
    return index < 0 ? null : index;
  }

  var date = first(StatementRole.date);
  final valueDate = first(StatementRole.valueDate);
  date ??= valueDate;
  final out = first(StatementRole.moneyOut),
      into = first(StatementRole.moneyIn);
  final balance = first(StatementRole.balance);
  var amount = first(StatementRole.amount);

  // "Debit / Credit" can name a column of Dr and Cr or one of amounts, and
  // "Type" can hold UPI or NEFT. What is in it decides.
  final markers = <int>[];
  for (final (column, role) in roles.indexed) {
    if (role != StatementRole.marker) continue;
    final values = [
      for (final row in rows.skip(best + 1))
        if (column < row.length &&
            date! < row.length &&
            parseStatementDate(row[date]) != null &&
            row[column].contains(RegExp('[A-Za-z0-9]')))
          row[column],
    ];
    if (values.isEmpty) continue;
    if (values.every((v) => parseMarker(v) != null)) {
      markers.add(column);
    } else if (amount == null &&
        out == null &&
        into == null &&
        values.every((v) => parseStatementMoney(v) != null)) {
      amount = column;
    }
  }
  final balanceMarker = balance != null && markers.contains(balance + 1)
      ? balance + 1
      : null;
  final others = markers.where((m) => m != balanceMarker);
  // With one marker beside the balance and none elsewhere, it is the amount's.
  final marker =
      others.where((m) => amount != null && m > amount).firstOrNull ??
      others.firstOrNull ??
      balanceMarker;
  if (amount == null && out == null && into == null) return null;
  return StatementColumns(
    headerRow: best,
    date: date!,
    valueDate: valueDate == date ? null : valueDate,
    description: first(StatementRole.description)!,
    moneyOut: out,
    moneyIn: into,
    amount: amount,
    marker: marker,
    balance: balance,
    balanceMarker: balanceMarker == marker ? null : balanceMarker,
    reference: first(StatementRole.reference),
  );
}

/// Describes a table for the owner to name its columns. Throws when the file
/// has no row with both a date and an amount.
UnknownStatement _describe(List<List<String>> rows) {
  final data = rows.indexWhere(
    (row) =>
        row.any((c) => parseStatementDate(c) != null) &&
        row.any(
          (c) =>
              parseStatementDate(c) == null &&
              (parseStatementMoney(c)?.paise ?? 0) != 0,
        ),
  );
  if (data < 0) throw _noRows;
  var header = data - 1;
  while (header >= 0 && rows[header].every((c) => c.trim().isEmpty)) {
    header--;
  }
  if (header >= 0 &&
      rows[header].where((c) => c.trim().isNotEmpty).length < 3) {
    header = -1;
  }
  final width = rows
      .skip(data)
      .take(20)
      .fold(0, (most, row) => row.length > most ? row.length : most);
  String at(int row, int column) =>
      column < rows[row].length ? rows[row][column].trim() : '';
  return UnknownStatement(
    headerRow: header >= 0 ? header : data - 1,
    labels: [
      for (var c = 0; c < width; c++)
        header >= 0 && at(header, c).isNotEmpty
            ? at(header, c)
            : 'Column ${c + 1}',
    ],
    samples: [
      for (var c = 0; c < width; c++)
        [for (var r = data; r < rows.length && r < data + 20; r++) at(r, c)]
                .where((v) => v.isNotEmpty)
                .firstOrNull ??
            '',
    ],
  );
}

/// Gives each amount a direction. Never guesses for a bank account: a plain
/// amount needs a sign elsewhere in the column or a balance that proves it.
void _settleSigns(
  List<_Row> rows,
  int? opening, {
  required bool card,
  required FormatException Function(int row, String what) unclear,
}) {
  final single = rows.where((r) => r.single).toList();
  if (card) {
    final plus = single.any((r) => !r.marked && r.sign == 1);
    for (final r in single) {
      // Spending has no sign on a card statement, and a minus is a refund,
      // unless the bank also prints a plus for money back.
      if (r.sign == null) {
        r.sign = -1;
      } else if (!r.marked && r.sign == -1 && !plus) {
        r.sign = 1;
      }
    }
    return;
  }
  if (single.every((r) => r.sign != null)) return;
  final known = {for (final r in single) ?r.sign};
  if (known.length == 1) {
    // Only the exceptions carry a mark.
    for (final r in single) {
      r.sign ??= -known.single;
    }
    return;
  }
  for (final newestFirst in [false, true]) {
    final order = newestFirst ? rows.reversed.toList() : rows;
    final signs = <int>[];
    var before = opening;
    for (final r in order) {
      final balance = r.balance;
      if (balance == null || before == null) break;
      final change = balance - before;
      if (change.abs() != r.paise || (r.sign ?? change.sign) != change.sign) {
        break;
      }
      signs.add(change.sign);
      before = balance;
    }
    if (signs.length == rows.length) {
      for (final (i, r) in order.indexed) {
        r.sign = signs[i];
      }
      return;
    }
  }
  final row = single.firstWhere((r) => r.sign == null);
  throw known.isEmpty
      ? const FormatException(
          "This file doesn't say which amounts are money in or money out. "
          'Use a download with Debit and Credit columns.',
        )
      : unclear(row.row, 'amount');
}

/// Whether each balance follows from the one before. Null when there is
/// nothing to check.
bool? _balancesAgree(List<_Row> rows, int? opening) {
  if (rows.any((r) => r.balance == null)) {
    return rows.every((r) => r.balance == null) ? null : false;
  }
  if (rows.length < 2 && opening == null) return null;
  bool follows(Iterable<_Row> order, int owed) {
    var before = opening;
    for (final r in order) {
      if (before != null &&
          before * owed + r.paise * r.sign! != r.balance! * owed) {
        return false;
      }
      before = r.balance;
    }
    return true;
  }

  // Oldest or newest first; a card's balance is what is owed.
  return follows(rows, 1) ||
      follows(rows.reversed, 1) ||
      follows(rows, -1) ||
      follows(rows.reversed, -1);
}
