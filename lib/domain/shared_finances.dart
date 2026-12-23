class SharedExpense {
  const SharedExpense({
    required this.title,
    required this.date,
    required this.amountPaise,
    required this.ownerId,
    required this.payerId,
    required this.ownerShareBps,
  });

  final String title, ownerId, payerId;
  final DateTime date;
  final int amountPaise, ownerShareBps;

  int balanceFor(String memberId) {
    final ownerShare = (amountPaise * ownerShareBps + 5000) ~/ 10000;
    final share = ownerId == memberId ? ownerShare : amountPaise - ownerShare;
    return payerId == memberId ? amountPaise - share : -share;
  }
}

typedef SharedRepayment = ({String payerId, int amountPaise});
typedef SharedMonthlyTotals = ({
  String ownerId,
  String month,
  int incomePaise,
  int expensePaise,
});
typedef SharedBudget = ({String id, String title, int limitPaise});

/// Only [ownerId] can change or delete a goal. Both partners can add to it.
typedef SharedGoal = ({
  String id,
  String ownerId,
  String title,
  int savedPaise,
  int targetPaise,
});
