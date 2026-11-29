import 'dart:convert';
import 'dart:typed_data';

import 'package:csv/csv.dart' as table;
import 'package:excel/excel.dart' as x;

import '../domain/ledger.dart';

class StatementLine {
  const StatementLine(this.key, this.date, this.description, this.signed);
  final String key, description;
  final DateTime date;
  final int signed;
  LedgerTransaction entry(
    String workspace,
    LedgerAccount account,
    String source,
  ) {
    final kind = signed > 0 ? TransactionKind.income : TransactionKind.expense;
    return LedgerTransaction(
      id: 'import-${account.id}-$key',
      workspaceId: workspace,
      title: description,
      date: date,
      kind: kind,
      category: 'Other',
      accountLabel: '${account.name} · $source',
      status: RecordStatus.verified,
      postings: [Posting(account.id, signed), Posting(kind.name, -signed)],
    );
  }
}

List<StatementLine> parseStatement(String extension, Uint8List bytes) {
  List<List<dynamic>> rows;
  if (extension == 'xlsx') {
    final book = x.Excel.decodeBytes(bytes);
    rows = [
      for (final row in book.tables.values.first.rows)
        [
          for (final cell in row)
            switch (cell?.value) {
              x.DateCellValue d =>
                d.asDateTimeLocal().toIso8601String().substring(0, 10),
              final v => v?.toString() ?? '',
            },
        ],
    ];
  } else if (extension == 'csv') {
    rows = table.csv.decode(utf8.decode(bytes));
  } else {
    throw const FormatException('Choose a CSV, XLSX or text PDF.');
  }
  return _parseRows(rows);
}

List<StatementLine> parsePdfText(String text) {
  List<List<dynamic>> rows;
  final lines = text
      .split(RegExp(r'[\r\n]+'))
      .where((l) => l.trim().isNotEmpty);
  rows = [
    ['date', 'description', 'amount'],
  ];
  for (final line in lines) {
    final m = RegExp(
      r'^(\d{4}-\d{2}-\d{2})\s+(.+?)\s+([+-]?[\d,]+(?:\.\d{1,2})?)$',
    ).firstMatch(line.trim());
    if (m != null) {
      rows.add([m[1], m[2], m[3]]);
    } else if (RegExp(r'^\d').hasMatch(line.trim())) {
      throw const FormatException('Unsupported PDF row. Use a CSV statement.');
    }
  }
  return _parseRows(rows);
}

List<StatementLine> _parseRows(List<List<dynamic>> rows) {
  if (rows.length < 2) {
    throw const FormatException('No supported statement rows found.');
  }
  final headers = rows.first
      .map((v) => v.toString().trim().toLowerCase())
      .toList();
  final cols = [
    for (final name in ['date', 'description', 'amount']) headers.indexOf(name),
  ];
  if (cols.contains(-1)) {
    throw const FormatException('Use Date, Description and Amount columns.');
  }
  final seen = <String, int>{};
  final lines = <StatementLine>[];
  for (final (i, row) in rows.skip(1).indexed) {
    String cell(int n) =>
        cols[n] < row.length ? row[cols[n]].toString().trim() : '';
    final raw = cell(0), date = DateTime.tryParse(raw), title = cell(1);
    final m = RegExp(r'^([+-]?)(\d{1,10})(?:\.(\d{1,2}))?$')
        .firstMatch(cell(2).replaceAll(',', ''));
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
    final fingerprint = base64Url.encode(
      utf8.encode(jsonEncode([raw, title, signed])),
    );
    final number = seen.update(fingerprint, (v) => v + 1, ifAbsent: () => 1);
    lines.add(StatementLine('$fingerprint-$number', date, title, signed));
  }
  return lines;
}

String ledgerCsv(Iterable<LedgerTransaction> tx) {
  String safe(String s) => RegExp(r'^[\s]*[=+@\-]').hasMatch(s) ? "'$s" : s;
  return table.csv.encode([
    ['Date', 'Description', 'Amount', 'Category', 'Type', 'Account'],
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
