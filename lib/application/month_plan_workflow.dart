part of 'app_controller.dart';

mixin _MonthPlanWorkflow on _BookState, _SavingsWorkflow, _PlanningWorkflow {
  MonthPlans get monthPlans => _savings.monthPlans;

  void saveMonthPlans(MonthPlans plans) {
    if (workspace != 'me') return;
    _savings.monthPlans = plans;
    _notifyDurable();
  }

  /// The planned payment each private record paid, by record id.
  Map<String, PlannerItem> get planByRecord {
    final plans = {for (final i in itemsFor('me')) i.id: i};
    final result = <String, PlannerItem>{};
    for (final e in _savings.paymentOccurrences.entries) {
      final at = e.value.indexOf('@');
      if (at > 0) {
        if (plans[e.value.substring(0, at)] case final plan?) {
          result[e.key] = plan;
        }
      }
    }
    for (final t in _repo.transactionsFor('me')) {
      if (!t.id.startsWith('bill-') || result.containsKey(t.id)) continue;
      for (final plan in plans.values) {
        if (t.id.startsWith('bill-${plan.id}-')) {
          result[t.id] = plan;
          break;
        }
      }
    }
    return result;
  }

  bool isPledgeRecord(LedgerTransaction record) => _isPledgeRecord(record);

  /// The goal a record put money towards.
  String? goalFundedBy(LedgerTransaction record) =>
      _savings.fundingByTransfer[record.id]?.goalId;

  /// Goals that already have a planned payment.
  Set<String> get goalsWithPlans => _savings.goalByPlan.values.toSet();
}
