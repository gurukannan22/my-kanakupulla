import 'ledger.dart';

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
