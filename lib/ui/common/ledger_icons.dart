import 'package:flutter/material.dart';

import '../../domain/categories.dart';
import '../../domain/gold_investment.dart';
import '../../domain/investment_product.dart';
import '../../domain/ledger.dart';
import '../../domain/loan_type.dart';
import '../theme.dart';
import 'menu_row.dart' show menuTileFill;
import 'tag_looks.dart';

/// Money that moved outside the owner's accounts.
const outsideIcon = Icons.door_front_door_outlined;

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
  GoldInvestmentType.physical => Icons.workspace_premium_outlined,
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
  'physical-gold' ||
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

/// The owner's icon for [category], or the app's own.
IconData categoryIcon(String category) =>
    tagIcon(tagsInUse.category(category)?.icon ?? '') ??
    usualCategoryIcon(category);

/// The icon [category] has until the owner chooses one.
IconData usualCategoryIcon(String category) => switch (category) {
  'Groceries' => Icons.shopping_basket_outlined,
  'Dining out' => Icons.restaurant_outlined,
  'Food delivery' => Icons.delivery_dining_outlined,
  'Tea and snacks' => Icons.local_cafe_outlined,
  'Office lunch' => Icons.lunch_dining_outlined,
  'Rent' => Icons.key_outlined,
  'Shared flat' => Icons.group_outlined,
  'Utilities' => Icons.bolt_rounded,
  'Electricity' => Icons.electric_bolt_outlined,
  'Cooking gas' => Icons.propane_tank_outlined,
  'Drinking water' => Icons.water_drop_outlined,
  'Maintenance' => Icons.apartment_outlined,
  'House help' => Icons.cleaning_services_outlined,
  'Home' => Icons.chair_outlined,
  'Repairs' => Icons.handyman_outlined,
  'Transport' => Icons.directions_bus_outlined,
  'Travel home' => Icons.home_work_outlined,
  'Cab and auto' => Icons.local_taxi_outlined,
  'Fuel' => Icons.local_gas_station_outlined,
  'Vehicle care' => Icons.two_wheeler_outlined,
  'Parking and tolls' => Icons.local_parking_outlined,
  'Partner' => Icons.favorite_outline_rounded,
  'Family' => Icons.family_restroom_outlined,
  'Friends' => Icons.groups_outlined,
  'Kids' => Icons.child_care_outlined,
  'Gifts' => Icons.card_giftcard_outlined,
  'Weddings & functions' => Icons.event_outlined,
  'Festivals' => Icons.celebration_outlined,
  'Donations' => Icons.volunteer_activism_outlined,
  'Pets' => Icons.pets_outlined,
  'Shopping' => Icons.shopping_bag_outlined,
  'Clothes' => Icons.checkroom_outlined,
  'Electronics' => Icons.devices_other_outlined,
  'Health' => Icons.local_hospital_outlined,
  'Medicines' => Icons.medication_outlined,
  'Fitness' => Icons.fitness_center_outlined,
  'Personal care' => Icons.content_cut_outlined,
  'Mobile & internet' => Icons.smartphone_outlined,
  'Subscriptions' => Icons.subscriptions_outlined,
  'Insurance' => Icons.health_and_safety_outlined,
  'Documents & fees' => Icons.description_outlined,
  'Bank charges' => Icons.account_balance_outlined,
  'Loan interest' => Icons.percent_rounded,
  'Taxes' => Icons.receipt_outlined,
  'Movies and outings' => Icons.movie_outlined,
  'Trips' => Icons.flight_takeoff_rounded,
  'Travel' => Icons.flight_takeoff_rounded,
  'Stay' => Icons.hotel_outlined,
  'Hobbies' => Icons.sports_esports_outlined,
  'Education' => Icons.school_outlined,
  'Work expenses' => Icons.work_outline_rounded,
  'Salary' => kindIcon(TransactionKind.income),
  'Bonus' => Icons.stars_outlined,
  'Freelance' => Icons.laptop_mac_rounded,
  'Business income' => Icons.storefront_outlined,
  'Interest' => Icons.percent_rounded,
  'Dividends' => Icons.pie_chart_outline_rounded,
  'Rent received' => Icons.key_outlined,
  'Cashback' => Icons.redeem_outlined,
  'Gift received' => Icons.card_giftcard_outlined,
  'Sold items' => Icons.sell_outlined,
  'Reimbursement' => Icons.assignment_return_outlined,
  'Card repayment' => Icons.swap_horiz_rounded,
  'Debt' => Icons.handshake_outlined,
  'Debt repayment' => Icons.payments_outlined,
  'Repayment' => Icons.handshake_outlined,
  _ => switch (categoryLike(category)?.name) {
    final like? when like != category => usualCategoryIcon(like),
    _ => Icons.receipt_long_outlined,
  },
};

/// The owner's colour for [category], or the app's own.
Tone categoryTone(String category) =>
    tagColors[tagsInUse.category(category)?.color]?.tone ??
    usualCategoryTone(category);

Tone usualCategoryTone(String category) => switch (category) {
  'Card repayment' => K.blue,
  'Debt' => K.peach,
  'Debt repayment' || 'Repayment' => K.sage,
  _ => switch (categoryLike(category)?.group) {
    CategoryGroup.food => K.peach,
    CategoryGroup.home => K.lilac,
    CategoryGroup.travel => K.blue,
    CategoryGroup.people => K.peach,
    CategoryGroup.shopping => K.sand,
    CategoryGroup.health => K.sage,
    CategoryGroup.bills => K.blue,
    CategoryGroup.fun => K.sand,
    CategoryGroup.growth => K.lilac,
    CategoryGroup.income || null => K.sage,
  },
};

/// The icon of each type of record, the same wherever one is added or shown:
/// ↗ out, ↙ in, both ways between own accounts, a handshake when paid back.
IconData kindIcon(TransactionKind kind) => switch (kind) {
  TransactionKind.income => Icons.south_west_rounded,
  TransactionKind.expense => Icons.north_east_rounded,
  TransactionKind.transfer => Icons.swap_horiz_rounded,
  TransactionKind.repayment => usualCategoryIcon('Repayment'),
};

/// The colour of each type of record under white text, in light and dark.
Color kindFill(TransactionKind kind) => switch (kind) {
  TransactionKind.income => const Color(0xff12693b),
  TransactionKind.expense => const Color(0xffb4521a),
  TransactionKind.transfer => const Color(0xff2f62b5),
  TransactionKind.repayment => const Color(0xff7a5a0f),
};

String kindLabel(TransactionKind kind) => switch (kind) {
  TransactionKind.income => 'Income',
  TransactionKind.expense => 'Expense',
  TransactionKind.transfer => 'Transfer',
  TransactionKind.repayment => 'Repayment',
};

/// [tone] as a full colour, deep enough for a white icon on it.
Color solidTone(Tone tone) {
  final hsl = HSLColor.fromColor(tone.fg);
  return menuTileFill(
    hsl
        .withSaturation((hsl.saturation * 1.15).clamp(0.0, .8))
        .withLightness(.46)
        .toColor(),
  );
}
