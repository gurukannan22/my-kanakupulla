import 'ledger.dart';

/// The rules of the one record screen, the same for a new record and a saved
/// one.

String defaultCategoryFor(TransactionKind kind) => switch (kind) {
  TransactionKind.income => 'Income',
  TransactionKind.repayment => 'Repayment',
  TransactionKind.transfer => 'Transfer',
  TransactionKind.expense => 'Other',
};

/// What to put right with the accounts before saving, or null.
///
/// [usable] holds the active accounts, and for a saved record also the ones it
/// already uses, so a record on an archived account can still be changed.
String? recordAccountProblem({
  required TransactionKind kind,
  required String? from,
  required String? to,
  required Set<String> usable,
}) {
  final transfer = kind == TransactionKind.transfer;
  final outside = from == outsideAccountId || to == outsideAccountId;
  if (usable.isEmpty && !outside) return 'Create an account first.';
  if (transfer && (from == null || to == null)) {
    return 'Choose both accounts for a transfer.';
  }
  bool valid(String? id) =>
      usable.contains(id) ||
      (id == outsideAccountId && kind != TransactionKind.repayment);
  if (!valid(from) || (transfer && !valid(to))) {
    return 'Select an active account before saving.';
  }
  if (transfer && from == to) {
    return 'Choose two different accounts for a transfer.';
  }
  return null;
}

/// Balanced postings of a plain record. [to] is needed for a transfer. With
/// [refund] an expense comes back into [from].
List<Posting> recordPostings(
  TransactionKind kind,
  int paise, {
  required String from,
  String? to,
  bool refund = false,
}) => switch (kind) {
  TransactionKind.income => [Posting(from, paise), Posting('income', -paise)],
  TransactionKind.repayment => [
    Posting(from, paise),
    Posting('equity', -paise),
  ],
  TransactionKind.transfer => [Posting(from, -paise), Posting(to!, paise)],
  TransactionKind.expense when refund => [
    Posting(from, paise),
    Posting('expense', -paise),
  ],
  TransactionKind.expense => [Posting(from, -paise), Posting('expense', paise)],
};

/// The accounts the latest record of [kind] used, for a new one to start with.
/// [records] come newest first. Refunds, corrections and records dated ahead
/// say nothing about habit, so they are passed over.
({String? from, String? to}) usualAccounts(
  TransactionKind kind,
  Iterable<LedgerTransaction> records, {
  required Set<String> usable,
  required DateTime now,
}) {
  for (final t in records) {
    if (t.kind != kind ||
        t.refundOf != null ||
        t.balanceAdjustmentPaise != null ||
        t.postings.length != 2 ||
        t.date.isAfter(now)) {
      continue;
    }
    final own = [
      for (final p in t.postings)
        if (usable.contains(p.accountId)) p,
    ];
    if (kind != TransactionKind.transfer) {
      if (own.length == 1) return (from: own.first.accountId, to: null);
    } else if (own.length == 2) {
      final out = own.where((p) => p.amountPaise < 0).firstOrNull;
      final into = own.where((p) => p.amountPaise > 0).firstOrNull;
      if (out != null && into != null) {
        return (from: out.accountId, to: into.accountId);
      }
    }
  }
  return (from: null, to: null);
}
