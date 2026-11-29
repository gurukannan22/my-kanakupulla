/// Values are signed integer paise; postings in a transaction must sum to zero.
enum AccountKind { asset, liability, income, expense, equity }

enum Visibility { private, shared, summaryOnly }

enum TransactionKind { expense, income, transfer }

enum RecordStatus { provisional, verified, needsReview }

class LedgerAccount {
  const LedgerAccount({
    required this.id,
    required this.name,
    required this.kind,
    required this.ownerId,
    this.visibility = Visibility.private,
  });
  final String id, name, ownerId;
  final AccountKind kind;
  final Visibility visibility;
}

class Posting {
  const Posting(this.accountId, this.amountPaise);
  final String accountId;
  final int amountPaise;
}

class LedgerTransaction {
  LedgerTransaction({
    required this.id,
    required this.workspaceId,
    required this.title,
    required this.date,
    required this.kind,
    required this.postings,
    this.status = RecordStatus.provisional,
    this.visibility = Visibility.private,
  }) {
    if (postings.length < 2 ||
        postings.fold<int>(0, (sum, p) => sum + p.amountPaise) != 0) {
      throw ArgumentError(
        'A transaction must have at least two balanced postings',
      );
    }
  }
  final String id, workspaceId, title;
  final DateTime date;
  final TransactionKind kind;
  final List<Posting> postings;
  final RecordStatus status;
  final Visibility visibility;
  int get amountPaise => postings.first.amountPaise.abs();
}

/// A visibility check for presentation only, never a substitute for backend rules.
bool canSeeTransaction({
  required String viewerId,
  required String ownerId,
  required Visibility visibility,
}) => viewerId == ownerId || visibility == Visibility.shared;

abstract interface class LedgerRepository {
  List<LedgerTransaction> transactionsFor(String workspaceId);
  List<LedgerAccount> accountsFor(String workspaceId);
  void addTransaction(LedgerTransaction transaction);
}
