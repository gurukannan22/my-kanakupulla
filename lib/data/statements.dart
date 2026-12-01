import 'dart:convert';
import 'dart:typed_data';

import 'package:cryptography/dart.dart';
import 'package:csv/csv.dart' as table;
import 'package:excel/excel.dart' as x;

import '../domain/ledger.dart';

class StatementLine {
  const StatementLine(
    this.key,
    this.date,
    this.description,
    this.signed, {
    this.hdfcLastFour,
    this.smsDeliveryKey,
    this.smsReceivedAt,
    this.referenceFingerprint,
  });
  final String key, description;
  final DateTime date;
  final int signed;

  // Optional on-device evidence; the raw SMS, sender and reference are not
  // stored in the book. The signed amount and bank date scope repeated alerts.
  final String? hdfcLastFour, smsDeliveryKey;
  final DateTime? smsReceivedAt;
  final String? referenceFingerprint;

  bool get hasStatementReference => key.startsWith('statement-v2:reference:');

  // This is evidence for an ambiguous overlap, not proof of duplication.
  String? get overlapSignature => hasStatementReference
      ? referenceFingerprint
      : key.startsWith('statement-v2:file:')
      ? key.split(':').last
      : null;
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

String statementFingerprint(DateTime date, String title, int signed) =>
    base64Url.encode(
      utf8.encode(
        jsonEncode([date.toIso8601String().substring(0, 10), title, signed]),
      ),
    );

String statementOverlapDigest(String signature) =>
    base64Url.encode(const DartSha256().hashSync(utf8.encode(signature)).bytes);

const _activityCsvColumns = [
  'Date',
  'Description',
  'Amount',
  'Category',
  'Type',
  'Account',
];

List<StatementLine> _parseRows(List<List<dynamic>> rows) {
  if (rows.isEmpty) {
    throw const FormatException('No supported statement rows found.');
  }
  final headers = rows.first
      .map(
        (v) => v
            .toString()
            .replaceFirst(RegExp(r'^\uFEFF'), '')
            .trim()
            .toLowerCase(),
      )
      .toList();
  // A report describes ledger records, not signed movements for one bank
  // account. In particular, an exported transfer has only one amount here.
  if (headers.length == _activityCsvColumns.length &&
      headers.toSet().containsAll(
        _activityCsvColumns.map((h) => h.toLowerCase()),
      )) {
    throw const FormatException(
      'This is an Activity export, not a bank statement. '
      'Choose a statement from your bank or card provider.',
    );
  }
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
