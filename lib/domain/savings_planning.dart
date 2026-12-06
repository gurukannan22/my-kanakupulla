/// A confirmed plan occurrence backed by an existing ledger transfer.
class GoalFunding {
  const GoalFunding({
    required this.goalId,
    required this.planId,
    required this.dueDay,
    required this.fromAccountId,
    required this.toAccountId,
  });

  final String goalId, planId, dueDay, fromAccountId, toAccountId;

  Map<String, String> toJson() => {
    'goal': goalId,
    'plan': planId,
    'due': dueDay,
    'from': fromAccountId,
    'to': toAccountId,
  };

  static GoalFunding? fromJson(Object? value) {
    if (value
        case {
          'goal': final String goal,
          'plan': final String plan,
          'due': final String due,
          'from': final String from,
          'to': final String to,
        }
        when goal.isNotEmpty &&
            plan.isNotEmpty &&
            DateTime.tryParse(due) != null &&
            from.isNotEmpty &&
            to.isNotEmpty &&
            from != to) {
      return GoalFunding(
        goalId: goal,
        planId: plan,
        dueDay: due,
        fromAccountId: from,
        toAccountId: to,
      );
    }
    return null;
  }
}

String savingsDay(DateTime date) => DateTime(
  date.year,
  date.month,
  date.day,
).toIso8601String().split('T').first;

class SavingsPlanning {
  SavingsPlanning();

  final goalByPlan = <String, String>{};
  final fundingByTransfer = <String, GoalFunding>{};
  final maturityByAccount = <String, DateTime>{};
  final goalByPurchase = <String, String>{};
  final paymentOccurrences = <String, String>{};

  Map<String, Object> toJson() => {
    if (goalByPlan.isNotEmpty) 'plans': goalByPlan,
    if (fundingByTransfer.isNotEmpty)
      'funding': fundingByTransfer.map(
        (id, funding) => MapEntry(id, funding.toJson()),
      ),
    if (maturityByAccount.isNotEmpty)
      'maturity': maturityByAccount.map(
        (id, date) => MapEntry(id, savingsDay(date)),
      ),
    if (goalByPurchase.isNotEmpty) 'purchases': goalByPurchase,
    if (paymentOccurrences.isNotEmpty) 'payments': paymentOccurrences,
  };

  factory SavingsPlanning.fromJson(Object? raw) {
    final value = SavingsPlanning();
    if (raw is! Map) return value;
    final plans = raw['plans'],
        funding = raw['funding'],
        maturities = raw['maturity'],
        purchases = raw['purchases'];
    void readGoalLinks(Object? raw, Map<String, String> target) {
      if (raw is! Map) return;
      for (final entry in raw.entries) {
        final id = entry.key, goal = entry.value;
        if (id is String && goal is String && goal.isNotEmpty) {
          target[id] = goal;
        }
      }
    }

    readGoalLinks(plans, value.goalByPlan);
    readGoalLinks(purchases, value.goalByPurchase);
    readGoalLinks(raw['payments'], value.paymentOccurrences);
    if (funding is Map) {
      for (final entry in funding.entries) {
        final id = entry.key, link = GoalFunding.fromJson(entry.value);
        if (id is String && link != null) value.fundingByTransfer[id] = link;
      }
    }
    if (maturities is Map) {
      for (final entry in maturities.entries) {
        final id = entry.key, day = entry.value;
        final date = day is String ? DateTime.tryParse(day) : null;
        if (id is String && date != null) {
          value.maturityByAccount[id] = date;
        }
      }
    }
    return value;
  }
}
