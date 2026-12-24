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
  if (usable.isEmpty) return 'Create an account first.';
  if (transfer && (from == null || to == null)) {
    return 'Choose both accounts for a transfer.';
  }
  if (!usable.contains(from) || (transfer && !usable.contains(to))) {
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
