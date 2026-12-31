import 'debt_plan.dart';
import 'earlier_instalments.dart';
import 'gold_investment.dart';
import 'gold_price.dart';
import 'ledger.dart';
import 'month_plan.dart';

/// A confirmed plan occurrence backed by an existing ledger transfer.
class GoalFunding {
  const GoalFunding({
    required this.goalId,
    required this.planId,
    required this.dueDay,
    required this.fromAccountId,
    required this.toAccountId,
    this.goldMg,
  });

  final String goalId, planId, dueDay, fromAccountId, toAccountId;
  final int? goldMg;

  Map<String, Object> toJson() => {
    'goal': goalId,
    'plan': planId,
    'due': dueDay,
    'from': fromAccountId,
    'to': toAccountId,
    'goldMg': ?goldMg,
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
        goldMg: value['goldMg'] is int && (value['goldMg'] as int) > 0
            ? value['goldMg'] as int
            : null,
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

  final goalByFundedDeposit = <String, String>{};
  final goalByPlan = <String, String>{};
  final goldGoals = <String, Goal>{};
  final fundingByTransfer = <String, GoalFunding>{};
  final maturityByAccount = <String, DateTime>{};
  final annualRateByAccount = <String, int>{};
  final offlineGoldPlans = <String, OfflineGoldPlanDetails>{};
  final goldHoldings = <String, GoldHolding>{};
  final earlierInstalments = <String, EarlierInstalments>{};
  final goalByPurchase = <String, String>{};
  final paymentOccurrences = <String, String>{};
  DebtPlan debtPlan = const DebtPlan();
  MonthPlans monthPlans = const MonthPlans();

  Map<String, Object> toJson() => {
    if (goalByFundedDeposit.isNotEmpty) 'fundedDeposits': goalByFundedDeposit,
    if (goalByPlan.isNotEmpty) 'plans': goalByPlan,
    if (goldGoals.isNotEmpty)
      'goldGoals': goldGoals.map(
        (id, goal) => MapEntry(id, {
          'title': goal.title,
          'detail': goal.detail,
          'icon': goal.icon,
          'target': goal.targetGoldMg,
          'saved': goal.savedGoldMg,
          'paused': goal.paused,
          if (goal.targetDate case final date?) 'targetDate': savingsDay(date),
          if (goal.reachedDate case final date?)
            'reachedDate': savingsDay(date),
        }),
      ),
    if (fundingByTransfer.isNotEmpty)
      'funding': fundingByTransfer.map(
        (id, funding) => MapEntry(id, funding.toJson()),
      ),
    if (maturityByAccount.isNotEmpty)
      'maturity': maturityByAccount.map(
        (id, date) => MapEntry(id, savingsDay(date)),
      ),
    if (annualRateByAccount.isNotEmpty) 'annualRates': annualRateByAccount,
    if (offlineGoldPlans.isNotEmpty)
      'offlineGoldPlans': offlineGoldPlans.map(
        (id, details) => MapEntry(id, details.toJson()),
      ),
    if (goldHoldings.isNotEmpty)
      'goldHoldings': goldHoldings.map(
        (id, holding) => MapEntry(id, holding.toJson()),
      ),
    if (earlierInstalments.isNotEmpty)
      'earlierInstalments': earlierInstalments.map(
        (id, earlier) => MapEntry(id, earlier.toJson()),
      ),
    if (goalByPurchase.isNotEmpty) 'purchases': goalByPurchase,
    if (paymentOccurrences.isNotEmpty) 'payments': paymentOccurrences,
    if (!debtPlan.isEmpty) 'debtPlan': debtPlan.toJson(),
    if (!monthPlans.isEmpty) 'monthPlans': monthPlans.toJson(),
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

    readGoalLinks(raw['fundedDeposits'], value.goalByFundedDeposit);
    readGoalLinks(plans, value.goalByPlan);
    readGoalLinks(purchases, value.goalByPurchase);
    readGoalLinks(raw['payments'], value.paymentOccurrences);
    value.debtPlan = DebtPlan.fromJson(raw['debtPlan']);
    value.monthPlans = MonthPlans.fromJson(raw['monthPlans']);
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
    if (raw['annualRates'] case final Map rates) {
      for (final entry in rates.entries) {
        final id = entry.key, rate = entry.value;
        if (id is String && rate is int && rate >= 0 && rate <= 10000) {
          value.annualRateByAccount[id] = rate;
        }
      }
    }
    if (raw['goldGoals'] case final Map goals) {
      for (final entry in goals.entries) {
        if (entry.key is! String) continue;
        if (entry.value
            case {
              'title': final String title,
              'target': final int target,
              'saved': final int saved,
            }
            when title.isNotEmpty && target > 0 && saved >= 0) {
          final goal = entry.value as Map;
          DateTime? date(String key) => goal[key] is String
              ? DateTime.tryParse(goal[key] as String)
              : null;
          final id = entry.key as String;
          value.goldGoals[id] = Goal(
            id: id,
            workspaceId: 'me',
            title: title,
            savedPaise: 0,
            targetPaise: 0,
            savedGoldMg: saved,
            targetGoldMg: target,
            detail: goal['detail'] is String ? goal['detail'] as String : '',
            icon: goal['icon'] is String ? goal['icon'] as String : 'gold',
            paused: goal['paused'] == true,
            targetDate: date('targetDate'),
            reachedDate: date('reachedDate'),
          );
        }
      }
    }
    if (raw['goldHoldings'] case final Map holdings) {
      for (final entry in holdings.entries) {
        final id = entry.key, holding = GoldHolding.fromJson(entry.value);
        if (id is String && holding != null) value.goldHoldings[id] = holding;
      }
    }
    if (raw['earlierInstalments'] case final Map entries) {
      for (final entry in entries.entries) {
        final id = entry.key;
        final earlier = EarlierInstalments.fromJson(entry.value);
        if (id is String && earlier != null) {
          value.earlierInstalments[id] = earlier;
        }
      }
    }
    if (raw['offlineGoldPlans'] case final Map plans) {
      for (final entry in plans.entries) {
        final id = entry.key;
        final details = OfflineGoldPlanDetails.fromJson(entry.value);
        if (id is String && details != null) {
          value.offlineGoldPlans[id] = details;
        }
      }
    }
    return value;
  }
}
