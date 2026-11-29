import '../domain/ledger.dart';

/// In-memory illustrative data. Nothing here is a real financial record.
/// Workspaces: 'me' (personal, always available) and 'together' (only
/// reachable while couple mode is linked).
class DemoRepository implements LedgerRepository {
  DemoRepository.empty() {
    _accounts.clear();
    _transactions.clear();
    _goals.clear();
  }

  DemoRepository();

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

  final List<LedgerAccount> _accounts = [
    LedgerAccount(
      id: 'bank',
      name: 'Salary account',
      kind: AccountKind.asset,
      ownerId: 'me',
      openingPaise: 28500000,
    ),
    LedgerAccount(
      id: 'card',
      name: 'Credit card',
      kind: AccountKind.liability,
      ownerId: 'me',
      openingPaise: -3425000,
      icon: 'card',
    ),
    LedgerAccount(
      id: 'invest',
      name: 'Investments',
      kind: AccountKind.asset,
      ownerId: 'me',
      openingPaise: 117500000,
      icon: 'invest',
    ),
    LedgerAccount(
      id: 'shared',
      name: 'Joint account',
      kind: AccountKind.asset,
      ownerId: 'me',
      visibility: Visibility.shared,
      openingPaise: 4800000,
    ),
  ];

  final List<LedgerTransaction> _transactions = [
    _tx(
      '1',
      'me',
      'Salary',
      1,
      TransactionKind.income,
      'bank',
      13500000,
      category: 'Salary',
      account: 'Salary account',
      status: RecordStatus.verified,
    ),
    _tx(
      '2',
      'me',
      'Groceries',
      28,
      TransactionKind.expense,
      'card',
      84250,
      category: 'Groceries',
      account: 'Credit card',
      status: RecordStatus.verified,
    ),
    LedgerTransaction(
      id: '3',
      workspaceId: 'me',
      title: 'Card payment',
      date: DateTime(2026, 11, 27),
      kind: TransactionKind.transfer,
      category: 'Card repayment',
      accountLabel: 'Salary → Credit card',
      status: RecordStatus.verified,
      postings: const [Posting('bank', -1850000), Posting('card', 1850000)],
    ),
    _tx(
      '4',
      'me',
      'Coffee',
      27,
      TransactionKind.expense,
      'bank',
      42000,
      category: 'Dining out',
      account: 'Detected via SMS',
      status: RecordStatus.needsReview,
    ),
    _tx(
      '5',
      'me',
      'Electricity bill',
      25,
      TransactionKind.expense,
      'bank',
      285000,
      category: 'Utilities',
      account: 'Auto-pay',
      status: RecordStatus.verified,
    ),
    _tx(
      '6',
      'me',
      'Streaming subscription',
      22,
      TransactionKind.expense,
      'card',
      64900,
      category: 'Subscriptions',
      account: 'Credit card',
      status: RecordStatus.verified,
    ),
    _tx(
      '7',
      'together',
      'Weekly groceries',
      26,
      TransactionKind.expense,
      'shared',
      360000,
      category: 'Groceries',
      split: const Split(paidByMe: true),
    ),
    _tx(
      '8',
      'together',
      'Dinner together',
      22,
      TransactionKind.expense,
      'shared',
      165000,
      category: 'Dining out',
      split: const Split(paidByMe: true),
    ),
    _tx(
      '9',
      'together',
      'Home broadband',
      20,
      TransactionKind.expense,
      'shared',
      149900,
      category: 'Utilities',
      split: const Split(paidByMe: false),
    ),
    _tx(
      '10',
      'together',
      'Home deep clean',
      18,
      TransactionKind.expense,
      'shared',
      420000,
      category: 'Home',
      split: const Split(paidByMe: true),
    ),
  ];

  final List<Goal> _goals = [
    Goal(
      id: 'g1',
      workspaceId: 'me',
      title: 'Emergency fund',
      detail: '6 months runway · Liquid FDs',
      savedPaise: 45000000,
      targetPaise: 60000000,
      icon: 'shield',
    ),
    Goal(
      id: 'g2',
      workspaceId: 'me',
      title: 'Monsoon trip',
      detail: 'Target Aug 2027 · Vacation',
      savedPaise: 6800000,
      targetPaise: 10000000,
      icon: 'travel',
    ),
    Goal(
      id: 'g3',
      workspaceId: 'me',
      title: 'New laptop',
      detail: 'Reached Oct 2026 · Work',
      savedPaise: 8500000,
      targetPaise: 8500000,
      icon: 'laptop',
    ),
    Goal(
      id: 'g4',
      workspaceId: 'together',
      title: 'Our home',
      detail: 'Down payment · Shared goal',
      savedPaise: 42000000,
      targetPaise: 200000000,
      icon: 'home',
    ),
    Goal(
      id: 'g5',
      workspaceId: 'together',
      title: 'Anniversary trip',
      detail: 'Target Feb 2027 · Shared goal',
      savedPaise: 6000000,
      targetPaise: 15000000,
      icon: 'travel',
    ),
  ];

  final List<Settlement> _settlements = [];

  static LedgerTransaction _tx(
    String id,
    String workspace,
    String title,
    int day,
    TransactionKind kind,
    String accountId,
    int paise, {
    String category = '',
    String account = '',
    RecordStatus status = RecordStatus.provisional,
    Split? split,
  }) {
    final signed = kind == TransactionKind.income ? paise : -paise;
    return LedgerTransaction(
      id: id,
      workspaceId: workspace,
      title: title,
      date: DateTime(2026, 11, day),
      kind: kind,
      category: category,
      accountLabel: account,
      status: status,
      visibility: workspace == 'together'
          ? Visibility.shared
          : Visibility.private,
      split: split,
      postings: [Posting(accountId, signed), Posting(kind.name, -signed)],
    );
  }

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
  void addAccount(LedgerAccount account) => _accounts.add(account);

  @override
  void addGoal(Goal goal) => _goals.add(goal);
}
