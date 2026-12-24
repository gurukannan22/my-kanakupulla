import '../domain/list_split_engine.dart';
import '../domain/lists.dart';
import '../domain/shared_finances.dart';

class TogetherFailure implements Exception {
  const TogetherFailure(this.message, {this.refused = false});

  /// The shared space will never take this change, so trying again is no use.
  final bool refused;
  final String message;

  @override
  String toString() => message;
}

class TogetherOverview {
  TogetherOverview({
    required this.memberId,
    this.workspaceId,
    this.partnerId,
    this.partnerName,
    this.inviteCode,
    this.inviteExpiresAt,
    this.linkedAt,
    this.walletId,
    this.expenseAccountId,
    Iterable<SharedExpense> expenses = const [],
    Iterable<SharedRepayment> repayments = const [],
    Iterable<SharedMonthlyTotals> summaries = const [],
    Iterable<SharedBudget> budgets = const [],
    Iterable<SharedGoal> goals = const [],
  }) : expenses = List.unmodifiable(expenses),
       repayments = List.unmodifiable(repayments),
       summaries = List.unmodifiable(summaries),
       budgets = List.unmodifiable(budgets),
       goals = List.unmodifiable(goals);

  final String memberId;
  final String? workspaceId,
      partnerId,
      partnerName,
      inviteCode,
      walletId,
      expenseAccountId;
  final DateTime? inviteExpiresAt, linkedAt;
  final List<SharedExpense> expenses;
  final List<SharedRepayment> repayments;
  final List<SharedMonthlyTotals> summaries;
  final List<SharedBudget> budgets;
  final List<SharedGoal> goals;

  int get balancePaise =>
      expenses.fold(0, (net, expense) => net + expense.balanceFor(memberId)) +
      repayments.fold(0, (net, repayment) {
        return net +
            (repayment.payerId == memberId
                ? repayment.amountPaise
                : -repayment.amountPaise);
      });

  int spendingIn(DateTime month) => expenses
      .where(
        (expense) =>
            expense.date.year == month.year &&
            expense.date.month == month.month,
      )
      .fold(0, (total, expense) => total + expense.amountPaise);
}

abstract interface class TogetherRepository {
  TogetherOverview? get cached;
  Future<TogetherOverview> refresh();
  Future<void> createInvite();
  Future<void> cancelInvite(String code);
  Future<bool> join(String code);
  Future<void> leave();
  Future<void> recordExpense(
    TogetherOverview overview, {
    required String title,
    required int amountPaise,
    required bool paidByMe,
    required int shareBps,
  });
  Future<void> settle(int expectedPaise, int amountPaise);
  Future<void> publishTotals(
    String workspaceId,
    SharedMonthlyTotals totals, {
    required bool replace,
  });
  Future<void> removeTotals(String workspaceId, String month);
  Future<void> addBudget(String workspaceId, String title, int limitPaise);
  Future<void> addGoal(String workspaceId, String title, int targetPaise);
  Future<void> contribute(String goalId, int amountPaise);

  /// Either partner can change or delete a shared budget.
  Future<void> updateBudget(String budgetId, String title, int limitPaise);
  Future<void> removeBudget(String budgetId);

  /// Only the partner who added a goal can change or delete it.
  Future<void> updateGoal(String goalId, String title, int targetPaise);
  Future<void> removeGoal(String goalId);
}

class TogetherListsSnapshot {
  const TogetherListsSnapshot({
    this.lists = const [],
    this.items = const [],
    this.members = const [],
    this.entries = const [],
    this.entryItems = const [],
    this.entryShares = const [],
    this.payments = const [],
  });

  final List<AppList> lists;
  final List<ListItem> items;
  final List<ListMember> members;
  final List<ListEntry> entries;
  final List<ListEntryItem> entryItems;
  final List<ListEntryShare> entryShares;
  final List<ListPayment> payments;

  Map<String, dynamic> toJson() => {
    'lists': [for (final l in lists) l.toJson()],
    'items': [for (final i in items) i.toJson()],
    'members': [for (final m in members) m.toJson()],
    'entries': [for (final e in entries) e.toJson()],
    'entryItems': [for (final i in entryItems) i.toJson()],
    'entryShares': [for (final s in entryShares) s.toJson()],
    'payments': [for (final p in payments) p.toJson()],
  };

  factory TogetherListsSnapshot.fromJson(Map<String, dynamic> j) {
    List<T> rows<T>(String key, T Function(Map<String, dynamic>) read) => [
      for (final row in j[key] as List? ?? const [])
        read(Map<String, dynamic>.from(row as Map)),
    ];
    return TogetherListsSnapshot(
      lists: rows('lists', AppList.fromJson),
      items: rows('items', ListItem.fromJson),
      members: rows('members', ListMember.fromJson),
      entries: rows('entries', ListEntry.fromJson),
      entryItems: rows('entryItems', ListEntryItem.fromJson),
      entryShares: rows('entryShares', ListEntryShare.fromJson),
      payments: rows('payments', ListPayment.fromJson),
    );
  }
}

abstract interface class TogetherListsGateway {
  Future<TogetherListsSnapshot> fetchTogetherLists(String workspaceId);

  /// Sends what differs between [snapshot] and [shared], the lists as this
  /// phone last had them in common with the partner.
  Future<void> pushTogetherLists(
    String workspaceId,
    TogetherListsSnapshot snapshot, {
    required TogetherListsSnapshot shared,
  });
}
