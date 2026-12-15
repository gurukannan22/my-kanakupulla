import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import '../theme.dart';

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
  _ => Icons.account_balance_outlined,
};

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
  _ => K.sage,
};

String kindLabel(TransactionKind kind) => switch (kind) {
  TransactionKind.income => 'Income',
  TransactionKind.expense => 'Expense',
  TransactionKind.transfer => 'Transfer',
};
