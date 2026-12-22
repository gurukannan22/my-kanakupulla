import 'package:flutter/material.dart';

import '../../domain/gold_investment.dart';
import '../../domain/investment_product.dart';
import '../../domain/ledger.dart';
import '../../domain/loan_type.dart';
import '../theme.dart';

IconData investmentProductIcon(InvestmentProduct product) => switch (product) {
  InvestmentProduct.mutualFund => Icons.pie_chart_outline_rounded,
  InvestmentProduct.elss => Icons.savings_outlined,
  InvestmentProduct.stock => Icons.candlestick_chart_outlined,
  InvestmentProduct.etf => Icons.stacked_line_chart_rounded,
  InvestmentProduct.bond => Icons.description_outlined,
  InvestmentProduct.government => Icons.assured_workload_outlined,
  InvestmentProduct.reit => Icons.apartment_outlined,
  InvestmentProduct.invit => Icons.domain_outlined,
  InvestmentProduct.ppf => Icons.shield_outlined,
  InvestmentProduct.epf => Icons.badge_outlined,
  InvestmentProduct.nps => Icons.elderly_outlined,
  InvestmentProduct.sukanya => Icons.school_outlined,
  InvestmentProduct.nsc => Icons.workspace_premium_outlined,
  InvestmentProduct.kvp => Icons.eco_outlined,
  InvestmentProduct.scss => Icons.health_and_safety_outlined,
  InvestmentProduct.mis => Icons.calendar_month_outlined,
};

IconData goldTypeIcon(GoldInvestmentType type) => switch (type) {
  GoldInvestmentType.digital => Icons.diamond_outlined,
  GoldInvestmentType.etf => Icons.candlestick_chart_outlined,
  GoldInvestmentType.offlinePlan => Icons.storefront_outlined,
};

IconData accountIcon(String key) => switch (key) {
  'cash' => Icons.currency_rupee_rounded,
  'card' => Icons.credit_card_rounded,
  'invest' => Icons.trending_up_rounded,
  'rd' => Icons.event_repeat_outlined,
  'fd' => Icons.lock_clock_outlined,
  'gold' ||
  'digital-gold' ||
  'gold-etf' ||
  'jewellery' => Icons.diamond_outlined,
  'loan' => Icons.request_quote_outlined,
  _ => switch (InvestmentProduct.fromKey(key)) {
    final product? => investmentProductIcon(product),
    null => Icons.account_balance_outlined,
  },
};

IconData loanTypeIcon(LoanType type) => switch (type) {
  LoanType.home || LoanType.homeTopUp => Icons.home_outlined,
  LoanType.property => Icons.apartment_outlined,
  LoanType.car => Icons.directions_car_outlined,
  LoanType.twoWheeler => Icons.two_wheeler_outlined,
  LoanType.personal => Icons.person_outline_rounded,
  LoanType.education => Icons.school_outlined,
  LoanType.gold => Icons.diamond_outlined,
  LoanType.securities => Icons.show_chart_rounded,
  LoanType.deposit => Icons.lock_clock_outlined,
  LoanType.insurance => Icons.health_and_safety_outlined,
  LoanType.business => Icons.storefront_outlined,
  LoanType.agriculture => Icons.agriculture_outlined,
  LoanType.consumer => Icons.devices_other_outlined,
  LoanType.cardEmi => Icons.credit_score_outlined,
  LoanType.payLater => Icons.shopping_bag_outlined,
  LoanType.overdraft => Icons.account_balance_wallet_outlined,
  LoanType.other => Icons.request_quote_outlined,
};

/// The icon for an account, using its loan type or investment product when it has one.
IconData ledgerAccountIcon(LedgerAccount account) {
  if (account.loanType case final loan?) return loanTypeIcon(loan);
  if (account.investmentProduct case final product?) {
    return investmentProductIcon(product);
  }
  return accountIcon(account.icon);
}

IconData goalIcon(String key) => switch (key) {
  'shield' => Icons.shield_outlined,
  'travel' => Icons.flight_takeoff_rounded,
  'laptop' => Icons.laptop_mac_rounded,
  'gold' => Icons.diamond_outlined,
  'home' => Icons.home_outlined,
  _ => Icons.flag_outlined,
};

IconData categoryIcon(String category) => switch (category) {
  'Salary' => Icons.south_west_rounded,
  'Groceries' => Icons.shopping_basket_outlined,
  'Dining out' => Icons.local_cafe_outlined,
  'Utilities' => Icons.bolt_rounded,
  'Subscriptions' => Icons.subscriptions_outlined,
  'Card repayment' => Icons.swap_horiz_rounded,
  'Home' => Icons.cleaning_services_outlined,
  'Debt' => Icons.handshake_outlined,
  'Debt repayment' => Icons.payments_outlined,
  'Repayment' => Icons.call_received_rounded,
  _ => Icons.receipt_long_outlined,
};

Tone categoryTone(String category) => switch (category) {
  'Salary' => K.sage,
  'Groceries' => K.peach,
  'Dining out' => K.sand,
  'Utilities' => K.blue,
  'Subscriptions' => K.lilac,
  'Card repayment' => K.blue,
  'Home' => K.lilac,
  'Debt' => K.peach,
  'Debt repayment' => K.sage,
  'Repayment' => K.sage,
  _ => K.sage,
};

String kindLabel(TransactionKind kind) => switch (kind) {
  TransactionKind.income => 'Income',
  TransactionKind.expense => 'Expense',
  TransactionKind.transfer => 'Transfer',
  TransactionKind.repayment => 'Repayment',
};
