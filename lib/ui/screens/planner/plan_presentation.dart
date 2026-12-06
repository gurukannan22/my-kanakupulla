import 'package:flutter/material.dart';

import '../../../domain/planner.dart';
import '../../theme.dart';

const planLabels = {
  PlanType.bill: 'Bills & subscriptions',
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

String planAmount(int amount) => money(amount, showPaise: amount % 100 != 0);

String calendarDate(DateTime date) => date.toIso8601String().substring(0, 10);
