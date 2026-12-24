import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/dart.dart';
import 'package:csv/csv.dart' as table;
import 'package:excel/excel.dart' as x;

import '../application/statement_identity.dart';
import '../domain/ledger.dart';
import '../domain/statement_columns.dart';
import '../domain/statement_line.dart';
import 'statement_layout.dart';
import 'statement_table.dart';
import 'statement_values.dart';
import 'xls_reader.dart';

export '../application/statement_identity.dart';
export '../domain/statement_columns.dart';
export '../domain/statement_line.dart';
export 'statement_layout.dart' show PageWord;
export 'statement_table.dart' show UnknownStatementLayout;

/// A statement's rows ready to review, and what to look out for in them.
typedef ReadStatement = ({List<StatementLine> lines, String? note});

/// The cells of a CSV, text or Excel file. What is inside decides, because
/// SBI names a tab-separated text file .xls.
List<List<String>> readStatementCells(Uint8List bytes) {
  if (isOldExcel(bytes)) return readXls(bytes);
  if (bytes.length > 3 && bytes[0] == 0x50 && bytes[1] == 0x4B) {
    final book = _openWorkbook(bytes);
    for (final sheet in book.tables.values) {
      final rows = [
        for (final row in sheet.rows)
          [
            for (final cell in row)
              switch (cell?.value) {
                x.DateCellValue d =>
                  d.asDateTimeLocal().toIso8601String().substring(0, 10),
                x.DateTimeCellValue d =>
                  d.asDateTimeLocal().toIso8601String().substring(0, 10),
                x.DoubleCellValue d => plainNumber(d.value),
                final v => v?.toString() ?? '',
              },
          ],
      ];
      if (rows.any((row) => row.any((c) => c.trim().isNotEmpty))) return rows;
    }
    return const [];
  }
  final text = decodeStatementText(bytes);
  if (RegExp(
    r'^\s*<(!doctype|html|table|\?xml)',
    caseSensitive: false,
  ).hasMatch(text)) {
    throw const FormatException(
      'This is a web page saved as Excel. Open it in a spreadsheet app and '
      'save it as XLSX or CSV.',
    );
  }
  return [
    for (final row in _delimited(text))
      [
        for (final cell in row)
          // Banks write ="00123" to keep the zeros in Excel.
          cell.toString().replaceFirstMapped(
            RegExp(r'^\s*="?(.*?)"?\s*$'),
            (m) => m[1]!,
          ),
      ],
  ];
}

x.Excel _openWorkbook(Uint8List bytes) {
  try {
    return x.Excel.decodeBytes(bytes);
  } catch (_) {
    // The reader gives up on some valid files, with many kinds of error.
    throw const FormatException(
      'This Excel file could not be read. Save it as CSV and try again.',
    );
  }
}

/// Splits a text file at the mark that separates the names of its columns. The
/// address lines above them can hold any other mark.
List<List<dynamic>> _delimited(String text) {
  List<List<dynamic>>? best;
  var bestRoles = 0;
  for (final mark in ['~|~', '\t', ',', ';', '|', '~', '^']) {
    if (!text.contains(mark)) continue;
    final rows = table.Csv(
      fieldDelimiter: mark,
      autoDetect: false,
    ).decode(text);
    for (final row in rows.take(80)) {
      final roles = {for (final cell in row) roleOfColumn(cell.toString())};
      if (isStatementHeader(roles) && roles.length > bestRoles) {
        (best, bestRoles) = (rows, roles.length);
      }
    }
  }
  return best ?? table.csv.decode(text);
}

/// Reads the cells of a statement. The app's own simple format, with ISO dates
/// and signed amounts, keeps its exact rules and import keys.
ReadStatement readStatementRows(
  List<List<String>> rows, {
  bool card = false,
  StatementColumns? columns,
}) {
  if (columns == null && _isSimpleFormat(rows)) {
    return (lines: _parseRows(rows), note: null);
  }
  _refuseActivityExport(rows);
  return _keyed(readStatementTable(rows, card: card, columns: columns));
}

/// Reads the words of a PDF or a scan.
ReadStatement readStatementPages(List<PageWord> words, {bool card = false}) {
  try {
    return (lines: parsePdfText(pageText(words)), note: null);
  } on FormatException {
    final rows = layoutTable(words);
    if (rows == null) {
      throw const FormatException(
        'No transaction table was found in this PDF. '
        "Use your bank's Excel or CSV download instead.",
      );
    }
    return _keyed(readStatementTable(rows, card: card, printed: true));
  }
}

List<StatementLine> parseStatement(
  String extension,
  Uint8List bytes, {
  bool card = false,
}) => readStatementRows(readStatementCells(bytes), card: card).lines;

List<StatementLine> parsePdfText(String text) {
  const unsupported = FormatException(
    'This PDF does not have a single clear amount per transaction. '
    'Use a CSV with Date, Description and signed Amount columns.',
  );
  final transaction = RegExp(
    r'^(\d{4}-\d{2}-\d{2})\s+(.+?)\s+([+-]?[\d,]+(?:\.\d{1,2})?)$',
  );
  final amountLike = RegExp(
    r'(?:^|\s)(?:[+−-][\d,.]+|\d[\d,]*\.\d+|\d{1,3}(?:,\d{2,3})+|'
    r'(?:₹|INR|Rs\.?)\s*[+−-]?[\d,.]+|\([\d,.]+\)|\d[\d,.]*\s*(?:DR|CR))(?=\s|$)',
    caseSensitive: false,
  );
  final endsInNumber = RegExp(r'(?:^|\s)\d+$');
  final balanceColumn = RegExp(
    r'\b(?:debit|credit|withdrawal|deposit|amount)\b.*\bbalance\b|'
    r'\bbalance\b.*\b(?:debit|credit|withdrawal|deposit|amount)\b|'
    r'^running\s+balance$',
    caseSensitive: false,
  );
  final rows = <List<dynamic>>[
    ['date', 'description', 'amount'],
  ];
  for (final raw in text.split(RegExp(r'[\r\n]+'))) {
    final line = raw.trim();
    if (line.isEmpty) continue;
    final m = transaction.firstMatch(line);
    if (m != null) {
      final description = m[2]!;
      // Extracted text has no reliable column positions. Refuse the whole
      // preview rather than guess which monetary token was the transaction.
      if (amountLike.hasMatch(description) ||
          (!m[3]!.startsWith('+') &&
              !m[3]!.startsWith('-') &&
              endsInNumber.hasMatch(description))) {
        throw unsupported;
      }
      rows.add([m[1], description, m[3]]);
    } else if (RegExp(r'^\d').hasMatch(line) || balanceColumn.hasMatch(line)) {
      throw unsupported;
    }
  }
  return _parseRows(rows);
}

const _activityCsvColumns = [
  'Date',
  'Description',
  'Amount',
  'Category',
  'Type',
  'Account',
];

List<String> _names(List<List<dynamic>> rows) => rows.isEmpty
    ? const []
    : [
        for (final v in rows.first)
          v
              .toString()
              .replaceFirst(RegExp(r'^\uFEFF'), '')
              .trim()
              .toLowerCase(),
      ];

// A report describes ledger records, not signed movements for one bank
// account. In particular, an exported transfer has only one amount here.
void _refuseActivityExport(List<List<dynamic>> rows) {
  final headers = _names(rows);
  if (headers.length == _activityCsvColumns.length &&
      headers.toSet().containsAll(
        _activityCsvColumns.map((h) => h.toLowerCase()),
      )) {
    throw const FormatException(
      'This is an Activity export, not a bank statement. '
      'Choose a statement from your bank or card provider.',
    );
  }
}

bool _isSimpleFormat(List<List<String>> rows) {
  final names = _names(rows);
  if (!names.toSet().containsAll(['date', 'description', 'amount'])) {
    return false;
  }
  if (names.map(roleOfColumn).contains(StatementRole.marker)) return false;
  final date = names.indexOf('date');
  return rows.length < 2 ||
      date >= rows[1].length ||
      RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(rows[1][date].trim());
}

List<StatementLine> _parseRows(List<List<dynamic>> rows) {
  if (rows.isEmpty) {
    throw const FormatException('No supported statement rows found.');
  }
  final headers = _names(rows);
  _refuseActivityExport(rows);
  if (rows.length < 2) {
    throw const FormatException('No supported statement rows found.');
  }
  final cols = [
    for (final name in ['date', 'description', 'amount']) headers.indexOf(name),
  ];
  if (cols.contains(-1)) {
    throw const FormatException('Use Date, Description and Amount columns.');
  }
  final refIndex = headers.indexOf('transaction id');
  final parsed = <(String, DateTime, String, int, String?)>[];
  final references = <String>{};
  for (final (i, row) in rows.skip(1).indexed) {
    String cell(int n) =>
        cols[n] < row.length ? row[cols[n]].toString().trim() : '';
    final raw = cell(0), date = DateTime.tryParse(raw), title = cell(1);
    final amount = cell(2);
    final validGrouping =
        !amount.contains(',') ||
        RegExp(
          r'^[+-]?(?:\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})*,\d{3})(?:\.\d{1,2})?$',
        ).hasMatch(amount);
    final m = validGrouping
        ? RegExp(r'^([+-]?)(\d{1,10})(?:\.(\d{1,2}))?$')
              .firstMatch(amount.replaceAll(',', ''))
        : null;
    if (date == null ||
        date.toIso8601String().substring(0, 10) != raw ||
        title.isEmpty ||
        m == null) {
      throw FormatException(
        'Check the date, description and amount on row ${i + 2}.',
      );
    }
    final signed =
        (int.parse(m[2]!) * 100 + int.parse((m[3] ?? '').padRight(2, '0'))) *
        (m[1] == '-' ? -1 : 1);
    if (signed == 0) throw FormatException('Zero amount on row ${i + 2}.');
    final fingerprint = statementFingerprint(date, title, signed);
    final rawReference = refIndex >= 0 && refIndex < row.length
        ? row[refIndex]?.toString().trim()
        : null;
    final reference = rawReference == null || rawReference.isEmpty
        ? null
        : rawReference;
    if (reference != null && !references.add(reference)) {
      throw FormatException('Repeated transaction ID on row ${i + 2}.');
    }
    parsed.add((fingerprint, date, title, signed, reference));
  }
  return _withKeys(parsed);
}

ReadStatement _keyed(({List<StatementEntry> entries, String? note}) read) {
  // A bank can reuse a reference, for a refund or a charge. With the date and
  // amount it names one payment; seen twice in a file it names none.
  String? key(StatementEntry e) => e.reference == null
      ? null
      : 'bank:${e.reference}:${e.date.toIso8601String().substring(0, 10)}:'
            '${e.signed}';
  final uses = <String, int>{};
  for (final entry in read.entries) {
    if (key(entry) case final k?) uses[k] = (uses[k] ?? 0) + 1;
  }
  return (
    lines: _withKeys([
      for (final e in read.entries)
        (
          statementFingerprint(e.date, e.description, e.signed),
          e.date,
          e.description,
          e.signed,
          uses[key(e)] == 1 ? key(e) : null,
        ),
    ]),
    note: read.note,
  );
}

/// Gives each row the key that stops it being imported twice.
List<StatementLine> _withKeys(
  List<(String, DateTime, String, int, String?)> parsed,
) {
  String hash(Object value) => base64Url.encode(
    const DartSha256().hashSync(utf8.encode(jsonEncode(value))).bytes,
  );
  final statementHash = hash([
    for (final (fingerprint, _, _, _, reference) in parsed)
      [fingerprint, reference],
  ]);
  final seen = <String, int>{};
  final lines = <StatementLine>[];
  for (final (fingerprint, date, title, signed, reference) in parsed) {
    final number = seen.update(fingerprint, (v) => v + 1, ifAbsent: () => 1);
    final key = reference == null
        ? 'statement-v2:file:$statementHash:$number:$fingerprint'
        : 'statement-v2:reference:${hash(reference)}';
    lines.add(
      StatementLine(
        key,
        date,
        title,
        signed,
        referenceFingerprint: reference == null ? null : fingerprint,
      ),
    );
  }
  return lines;
}

String ledgerCsv(Iterable<LedgerTransaction> tx) {
  String safe(String s) => RegExp(r'^[\s]*[=+@\-]').hasMatch(s) ? "'$s" : s;
  return table.csv.encode([
    _activityCsvColumns,
    for (final t in tx)
      [
        t.date.toIso8601String().substring(0, 10),
        safe(t.title),
        '${t.postings.first.amountPaise < 0 ? '-' : ''}${t.amountPaise ~/ 100}.${(t.amountPaise % 100).toString().padLeft(2, '0')}',
        safe(t.category),
        t.balanceAdjustmentPaise == null ? t.kind.name : 'adjustment',
        safe(t.accountLabel),
      ],
  ]);
}
