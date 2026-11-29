import '../domain/ledger.dart';

class DemoRepository implements LedgerRepository {
  final List<LedgerAccount> _accounts = const [
    LedgerAccount(
      id: 'bank',
      name: 'Everyday account',
      kind: AccountKind.asset,
      ownerId: 'me',
    ),
    LedgerAccount(
      id: 'card',
      name: 'Credit card',
      kind: AccountKind.liability,
      ownerId: 'me',
    ),
    LedgerAccount(
      id: 'shared',
      name: 'Shared account',
      kind: AccountKind.asset,
      ownerId: 'me',
      visibility: Visibility.shared,
    ),
  ];
  final List<LedgerTransaction> _transactions = [
    LedgerTransaction(
      id: '1',
      workspaceId: 'me',
      title: 'Groceries',
      date: DateTime(2026, 11, 26),
      kind: TransactionKind.expense,
      postings: const [Posting('bank', -184500), Posting('expense', 184500)],
    ),
    LedgerTransaction(
      id: '2',
      workspaceId: 'me',
      title: 'Salary',
      date: DateTime(2026, 11, 24),
      kind: TransactionKind.income,
      status: RecordStatus.verified,
      postings: const [Posting('bank', 8500000), Posting('income', -8500000)],
    ),
    LedgerTransaction(
      id: '3',
      workspaceId: 'me',
      title: 'Card payment',
      date: DateTime(2026, 11, 21),
      kind: TransactionKind.transfer,
      postings: const [Posting('bank', -1245000), Posting('card', 1245000)],
    ),
    LedgerTransaction(
      id: '4',
      workspaceId: 'together',
      title: 'Dinner together',
      date: DateTime(2026, 11, 22),
      kind: TransactionKind.expense,
      visibility: Visibility.shared,
      postings: const [Posting('shared', -165000), Posting('expense', 165000)],
    ),
  ];
  @override
  List<LedgerTransaction> transactionsFor(String workspaceId) =>
      _transactions.where((t) => t.workspaceId == workspaceId).toList()
        ..sort((a, b) => b.date.compareTo(a.date));
  @override
  List<LedgerAccount> accountsFor(String workspaceId) => _accounts
      .where(
        (a) => workspaceId == 'me'
            ? a.ownerId == 'me'
            : workspaceId == 'together' && a.visibility == Visibility.shared,
      )
      .toList();
  @override
  void addTransaction(LedgerTransaction transaction) =>
      _transactions.add(transaction);
}
