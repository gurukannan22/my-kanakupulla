import 'package:flutter/material.dart';

import '../../../domain/planner.dart';
import '../../theme.dart';
import '../../common/full_date.dart';

const planLabels = {
  PlanType.bill: 'Planned payments',
  PlanType.shopping: 'Shopping list',
  PlanType.warranty: 'Warranties',
  PlanType.investment: 'Investment valuations',
  PlanType.loan: 'Loans',
  PlanType.card: 'Card statements',
  PlanType.template: 'Expense templates',
  PlanType.rule: 'Category rules',
  PlanType.receipt: 'Receipts',
};

/// What one entry of each kind is called, for its form and its add button.
const planItemNames = {
  PlanType.bill: 'payment',
  PlanType.shopping: 'item',
  PlanType.warranty: 'warranty',
  PlanType.investment: 'valuation',
  PlanType.loan: 'loan',
  PlanType.card: 'statement',
  PlanType.template: 'template',
  PlanType.rule: 'rule',
  PlanType.receipt: 'receipt',
};

/// The title and message of each list while it is empty.
const planEmpty = {
  PlanType.bill: (
    'No planned payments yet',
    'Add rent, bills or an EMI to see what is due and when.',
  ),
  PlanType.shopping: ('Nothing to buy yet', 'Add what you need to buy.'),
  PlanType.warranty: (
    'No warranties yet',
    'Add a phone or an appliance to know when its cover ends.',
  ),
  PlanType.investment: (
    'No investments or valuations yet',
    'Add an investment account or record a valuation to track it here.',
  ),
  PlanType.loan: (
    'No personal loans yet',
    'Add an EMI, personal, or vehicle loan to track principal, interest, and '
        'repayments.',
  ),
  PlanType.card: (
    'No card statements yet',
    'Add a statement to see what you owe and by when.',
  ),
  PlanType.template: (
    'No templates yet',
    'Save rent, tea or your bus fare once, then add it in one tap.',
  ),
  PlanType.rule: (
    'No category rules yet',
    'Choose the category for a shop once, and new records there use it.',
  ),
  PlanType.receipt: (
    'No receipts yet',
    'Add a photo of a bill to keep it and find it later.',
  ),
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

String planDateLabel(DateTime date, {DateTime? now}) {
  final reference = now ?? DateTime.now();
  return date.year == reference.year ? dayMonth(date) : fullDate(date);
}
