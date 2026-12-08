import 'package:flutter/material.dart';

import '../../../domain/planner.dart';
import '../../theme.dart';

const planLabels = {
  PlanType.bill: 'Planned payments',
  PlanType.shopping: 'Shopping list',
  PlanType.warranty: 'Warranties',
  PlanType.investment: 'Investment valuations',
  PlanType.loan: 'Debt balances',
  PlanType.card: 'Card statements',
  PlanType.template: 'Expense templates',
  PlanType.rule: 'Category rules',
  PlanType.receipt: 'Receipts',
};

const planIcons = {
  PlanType.bill: Icons.event_repeat_outlined,
  PlanType.shopping: Icons.shopping_bag_outlined,
  PlanType.warranty: Icons.verified_user_outlined,
  PlanType.investment: Icons.trending_up_rounded,
  PlanType.loan: Icons.request_quote_outlined,
  PlanType.card: Icons.credit_card_outlined,
  PlanType.template: Icons.copy_all_outlined,
  PlanType.rule: Icons.category_outlined,
  PlanType.receipt: Icons.receipt_outlined,
};

const planColors = {
  PlanType.bill: Color(0xff2e86c1),
  PlanType.shopping: Color(0xff9b59b6),
  PlanType.warranty: Color(0xff1e9e9e),
  PlanType.investment: Color(0xff3b9c57),
  PlanType.loan: Color(0xffd65345),
  PlanType.card: Color(0xff3d6bc4),
  PlanType.template: Color(0xff268c88),
  PlanType.rule: Color(0xff6b52b8),
  PlanType.receipt: Color(0xffd97324),
};

String planAmount(int amount) => money(amount, showPaise: amount % 100 != 0);

String calendarDate(DateTime date) => date.toIso8601String().substring(0, 10);

String planDateLabel(DateTime date, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  return date.year == reference.year
      ? dayMonth(date)
      : '${date.day} ${monthShort(date.month)} ${date.year}';
}
