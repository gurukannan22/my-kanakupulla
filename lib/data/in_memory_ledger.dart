import '../domain/ledger.dart';

/// Working ledger loaded from storage or created empty for a new book.
class InMemoryLedger implements LedgerRepository {
  InMemoryLedger({
    Iterable<LedgerAccount> accounts = const [],
    Iterable<LedgerTransaction> transactions = const [],
    Iterable<Goal> goals = const [],
  }) : _accounts = [...accounts],
       _transactions = [...transactions],
       _goals = [...goals];

  final List<LedgerAccount> _accounts;
  final List<LedgerTransaction> _transactions;
  final List<Goal> _goals;
  final List<Settlement> _settlements = [];

  @override
  void removeTransaction(String space, String id) =>
      _transactions.removeWhere((t) => t.workspaceId == space && t.id == id);

  @override
  void updateGoal(Goal goal) {
    final i = _goals.indexWhere(
      (g) => g.workspaceId == goal.workspaceId && g.id == goal.id,
    );
    if (i < 0) throw StateError('Unknown goal');
    _goals[i] = goal;
  }

  @override
  void removeGoal(Goal goal) => _goals.removeWhere(
    (g) => g.workspaceId == goal.workspaceId && g.id == goal.id,
  );

  @override
  List<LedgerTransaction> transactionsFor(String workspaceId) =>
      _transactions.where((t) => t.workspaceId == workspaceId).toList()
        ..sort((a, b) => b.date.compareTo(a.date));

  @override
  List<LedgerAccount> accountsFor(String workspaceId) => _accounts
      .where(
        (a) => workspaceId == 'me'
            ? a.ownerId == 'me' && a.visibility == Visibility.private
            : workspaceId == 'together' && a.visibility == Visibility.shared,
      )
      .toList();

  @override
  List<Goal> goalsFor(String workspaceId) =>
      _goals.where((g) => g.workspaceId == workspaceId).toList();

  @override
  List<Settlement> get settlements => List.unmodifiable(_settlements);

  @override
  void addTransaction(LedgerTransaction transaction) =>
      _transactions.add(transaction);

  @override
  void addSettlement(Settlement settlement) => _settlements.add(settlement);

  @override
  void updateAccount(LedgerAccount account) {
    final index = _accounts.indexWhere((a) => a.id == account.id);
    if (index < 0) throw StateError('Unknown account');
    _accounts[index] = account;
  }

  @override
  void removeAccount(LedgerAccount account) => _accounts.remove(account);

  @override
  void addAccount(LedgerAccount account) => _accounts.add(account);

  @override
  void addGoal(Goal goal) => _goals.add(goal);
}
