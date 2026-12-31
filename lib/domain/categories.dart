import 'ledger.dart';
import 'money_message.dart' show merchantCategory;

/// Where a category sits in the picker.
enum CategoryGroup {
  food('Food'),
  home('Home and flat'),
  travel('Getting around'),
  people('People'),
  shopping('Shopping'),
  health('Health and care'),
  bills('Bills and fees'),
  fun('Fun and trips'),
  growth('Work and learning'),
  income('Income');

  const CategoryGroup(this.label);
  final String label;
}

/// A ready-made category. Records keep only the [name], so an owner's own
/// names work the same way everywhere.
class CategoryInfo {
  const CategoryInfo(this.name, this.group, [this.words = '']);
  final String name;
  final CategoryGroup group;

  /// Other words people type or see for it, space separated. A word with an
  /// underscore stands for a phrase.
  final String words;

  Iterable<String> get keywords =>
      words.split(' ').where((w) => w.isNotEmpty).map(_phrase);

  static String _phrase(String word) => word.replaceAll('_', ' ');
}

const categoryCatalogue = <CategoryInfo>[
  // Food
  CategoryInfo(
    'Groceries',
    CategoryGroup.food,
    'vegetables fruits rice kirana provisions supermarket milk eggs',
  ),
  CategoryInfo(
    'Dining out',
    CategoryGroup.food,
    'restaurant hotel dinner lunch biryani dosa mess',
  ),
  CategoryInfo(
    'Food delivery',
    CategoryGroup.food,
    'swiggy zomato order_in parcel',
  ),
  CategoryInfo(
    'Tea and snacks',
    CategoryGroup.food,
    'tea coffee chai snacks juice bakery sweets ice_cream',
  ),
  CategoryInfo('Office lunch', CategoryGroup.food, 'canteen cafeteria tiffin'),
  // Home and flat
  CategoryInfo(
    'Rent',
    CategoryGroup.home,
    'house_rent flat_rent room_rent pg hostel landlord',
  ),
  CategoryInfo(
    'Shared flat',
    CategoryGroup.home,
    'flatmate roommate room_share common_expense',
  ),
  CategoryInfo(
    'Utilities',
    CategoryGroup.home,
    'water_bill utility_bill municipal',
  ),
  CategoryInfo(
    'Electricity',
    CategoryGroup.home,
    'eb_bill current_bill tneb bescom kseb mescom power_bill electricity_bill',
  ),
  CategoryInfo(
    'Cooking gas',
    CategoryGroup.home,
    'cylinder indane lpg bharat_gas',
  ),
  CategoryInfo(
    'Drinking water',
    CategoryGroup.home,
    'water_can bubbletop ro purifier water_purifier',
  ),
  CategoryInfo(
    'Maintenance',
    CategoryGroup.home,
    'apartment_maintenance society association',
  ),
  CategoryInfo(
    'House help',
    CategoryGroup.home,
    'maid cook cleaner laundry ironing dhobi',
  ),
  CategoryInfo(
    'Home',
    CategoryGroup.home,
    'furniture decor cleaning kitchen utensils bedsheet',
  ),
  CategoryInfo(
    'Repairs',
    CategoryGroup.home,
    'plumber electrician carpenter service_charge',
  ),
  // Getting around
  CategoryInfo(
    'Transport',
    CategoryGroup.travel,
    'bus metro train_pass share_auto local_train',
  ),
  CategoryInfo(
    'Travel home',
    CategoryGroup.travel,
    'native hometown visit_parents parents_home home_town',
  ),
  CategoryInfo(
    'Cab and auto',
    CategoryGroup.travel,
    'uber ola rapido namma_yatri taxi auto',
  ),
  CategoryInfo('Fuel', CategoryGroup.travel, 'petrol diesel cng ev_charging'),
  CategoryInfo(
    'Vehicle care',
    CategoryGroup.travel,
    'bike_service car_service tyre puncture car_wash',
  ),
  CategoryInfo(
    'Parking and tolls',
    CategoryGroup.travel,
    'parking toll fastag',
  ),
  // People
  CategoryInfo(
    'Partner',
    CategoryGroup.people,
    'girlfriend boyfriend date wife husband anniversary',
  ),
  CategoryInfo(
    'Family',
    CategoryGroup.people,
    'mother father parents amma appa sent_home sister brother',
  ),
  CategoryInfo('Friends', CategoryGroup.people, 'hangout treat party'),
  CategoryInfo('Kids', CategoryGroup.people, 'diapers toys baby'),
  CategoryInfo(
    'Gifts',
    CategoryGroup.people,
    'birthday wedding_gift gift moi flowers',
  ),
  CategoryInfo(
    'Weddings & functions',
    CategoryGroup.people,
    'wedding marriage engagement housewarming ceremony function reception catering event',
  ),
  CategoryInfo(
    'Festivals',
    CategoryGroup.people,
    'diwali pongal christmas eid crackers onam',
  ),
  CategoryInfo(
    'Donations',
    CategoryGroup.people,
    'temple church mosque charity donation',
  ),
  CategoryInfo('Pets', CategoryGroup.people, 'dog cat vet pet_food'),
  // Shopping
  CategoryInfo(
    'Shopping',
    CategoryGroup.shopping,
    'amazon flipkart meesho online_order mall',
  ),
  CategoryInfo(
    'Clothes',
    CategoryGroup.shopping,
    'dress shirt saree shoes myntra ajio tailor',
  ),
  CategoryInfo(
    'Electronics',
    CategoryGroup.shopping,
    'phone laptop charger earphones gadget appliance',
  ),
  // Health and care
  CategoryInfo(
    'Health',
    CategoryGroup.health,
    'doctor hospital clinic scan blood_test dentist',
  ),
  CategoryInfo(
    'Medicines',
    CategoryGroup.health,
    'pharmacy medical_shop tablets apollo_pharmacy pharmeasy',
  ),
  CategoryInfo('Fitness', CategoryGroup.health, 'gym yoga protein cult turf'),
  CategoryInfo(
    'Personal care',
    CategoryGroup.health,
    'haircut salon barber parlour cosmetics skincare',
  ),
  // Bills and fees
  CategoryInfo(
    'Mobile & internet',
    CategoryGroup.bills,
    'recharge jio airtel vi_recharge wifi broadband data_pack dth cable_tv tata_play dish_tv sun_direct',
  ),
  CategoryInfo(
    'Subscriptions',
    CategoryGroup.bills,
    'netflix prime hotstar spotify youtube_premium claude chatgpt',
  ),
  CategoryInfo(
    'Insurance',
    CategoryGroup.bills,
    'premium lic term_plan health_insurance',
  ),
  CategoryInfo(
    'Documents & fees',
    CategoryGroup.bills,
    'passport licence rc stamp notary xerox courier',
  ),
  CategoryInfo(
    'Bank charges',
    CategoryGroup.bills,
    'annual_fee late_fee penalty gst_charge',
  ),
  CategoryInfo(
    'Loan interest',
    CategoryGroup.bills,
    'gold_loan_interest home_loan_interest personal_loan_interest emi_interest interest_paid',
  ),
  CategoryInfo(
    'Taxes',
    CategoryGroup.bills,
    'income_tax property_tax gst advance_tax',
  ),
  // Fun and trips
  CategoryInfo(
    'Movies and outings',
    CategoryGroup.fun,
    'cinema bookmyshow pvr inox beach park concert',
  ),
  CategoryInfo(
    'Trips',
    CategoryGroup.fun,
    'flight train_ticket irctc hotel_booking oyo airbnb tour',
  ),
  CategoryInfo(
    'Hobbies',
    CategoryGroup.fun,
    'games cricket music camera books_novel',
  ),
  // Work and learning
  CategoryInfo(
    'Education',
    CategoryGroup.growth,
    'school_fees course exam tuition college udemy fees books',
  ),
  CategoryInfo(
    'Work expenses',
    CategoryGroup.growth,
    'office reimbursement client coworking',
  ),
  // Income
  CategoryInfo('Salary', CategoryGroup.income, 'pay stipend wages'),
  CategoryInfo('Bonus', CategoryGroup.income, 'incentive variable_pay'),
  CategoryInfo('Freelance', CategoryGroup.income, 'side_income project client'),
  CategoryInfo('Business income', CategoryGroup.income, 'shop sales'),
  CategoryInfo(
    'Interest',
    CategoryGroup.income,
    'fd_interest savings_interest',
  ),
  CategoryInfo('Dividends', CategoryGroup.income, 'shares mutual_fund'),
  CategoryInfo('Rent received', CategoryGroup.income, 'tenant'),
  CategoryInfo('Cashback', CategoryGroup.income, 'rewards offer scratch_card'),
  CategoryInfo(
    'Gift received',
    CategoryGroup.income,
    'moi birthday family_money',
  ),
  CategoryInfo('Sold items', CategoryGroup.income, 'olx resale scrap'),
  CategoryInfo('Reimbursement', CategoryGroup.income, 'claim office_claim'),
];

/// Names the app gives a record when no category was chosen, or that come
/// from another flow. They are not offered as choices.
const systemCategories = <String>{
  'income',
  'transfer',
  'other',
  'repayment',
  'debt repayment',
  'card repayment',
};

/// Names other flows write themselves, such as a loan payment. Renaming one
/// would only last until the next such record.
const _flowCategories = <String>{
  'debt',
  'adjustment',
  'valuation adjustment',
  'loan fees',
  'jewellery',
  'deposit payout',
  'shared',
};

/// Whether the app writes [name] itself, so the owner cannot take or change it.
bool isAppCategory(String name) {
  final key = name.trim().toLowerCase();
  return systemCategories.contains(key) || _flowCategories.contains(key);
}

final Map<String, CategoryInfo> _byName = {
  for (final c in categoryCatalogue) c.name.toLowerCase(): c,
};

CategoryInfo? categoryInfo(String name) => _byName[name.trim().toLowerCase()];

final _nearest = <String, CategoryInfo?>{};

/// The ready-made category closest to an owner's own [name], for its icon and
/// colour only: 'Petrol' looks like Fuel. The record keeps its own name.
CategoryInfo? categoryLike(String name) {
  final text = name.trim().toLowerCase();
  if (text.isEmpty) return null;
  final known = _byName[text];
  if (known != null) return known;
  if (_nearest.length > 500) _nearest.clear();
  return _nearest.putIfAbsent(text, () {
    if (text == 'food') return _byName['dining out'];
    for (final c in categoryCatalogue) {
      if (_hasWord(text, c.name.toLowerCase()) ||
          c.keywords.any((w) => _hasWord(text, w))) {
        return c;
      }
    }
    return null;
  });
}

/// Ready-made categories for [kind].
List<CategoryInfo> categoriesFor(TransactionKind kind) => [
  for (final c in categoryCatalogue)
    if ((c.group == CategoryGroup.income) == (kind == TransactionKind.income))
      c,
];

/// The owner's categories for [kind], most used in the last 90 days first,
/// then older ones. System names are left out.
List<String> usedCategories(
  Iterable<LedgerTransaction> history,
  TransactionKind kind, {
  required DateTime now,
}) {
  final since = now.subtract(const Duration(days: 90));
  final recent = <String, int>{}, total = <String, int>{};
  final shown = <String, String>{};
  for (final t in history) {
    final name = t.category.trim();
    final key = name.toLowerCase();
    if (t.kind != kind || key.isEmpty || systemCategories.contains(key)) {
      continue;
    }
    shown.putIfAbsent(key, () => name);
    total[key] = (total[key] ?? 0) + 1;
    if (t.date.isAfter(since)) recent[key] = (recent[key] ?? 0) + 1;
  }
  final keys = shown.keys.toList()
    ..sort((a, b) {
      final byRecent = (recent[b] ?? 0).compareTo(recent[a] ?? 0);
      if (byRecent != 0) return byRecent;
      final byTotal = total[b]!.compareTo(total[a]!);
      return byTotal != 0 ? byTotal : a.compareTo(b);
    });
  return [for (final key in keys) shown[key]!];
}

bool _hasWord(String text, String word) =>
    RegExp('(?:^|[^a-z0-9])${RegExp.escape(word)}(?:\$|[^a-z0-9])')
        .hasMatch(text);

bool _matchesQuery(String text, String q) =>
    q.length <= 2 ? _hasWord(text, q) : text.contains(q);

/// Whether a category called [name] fits what the owner typed: its name, its
/// group or one of its other words.
bool categoryMatches(String name, String query) {
  final q = query.trim().toLowerCase();
  if (q.isEmpty || _matchesQuery(name.toLowerCase(), q)) return true;
  final info = categoryInfo(name);
  return info != null &&
      (_matchesQuery(info.group.label.toLowerCase(), q) ||
          info.keywords.any((w) => _matchesQuery(w, q)));
}

/// A category for a record titled [title]: the one last used for the same
/// title, else one whose name or words appear in it, else the merchant list.
String? categoryForTitle(
  String title,
  TransactionKind kind,
  Iterable<LedgerTransaction> history, {
  bool Function(String name)? skip,
}) {
  final text = title.trim().toLowerCase();
  if (text.length < 3) return null;
  LedgerTransaction? last;
  for (final t in history) {
    if (t.kind == kind &&
        (t.title.trim().toLowerCase() == text ||
            t.payeeName.toLowerCase() == text) &&
        t.category.trim().isNotEmpty &&
        !systemCategories.contains(t.category.trim().toLowerCase()) &&
        (last == null || t.date.isAfter(last.date))) {
      last = t;
    }
  }
  bool allowed(String name) => !(skip?.call(name) ?? false);
  if (last != null && allowed(last.category)) return last.category.trim();
  for (final c in categoriesFor(kind)) {
    if (!allowed(c.name)) continue;
    if (_hasWord(text, c.name.toLowerCase()) ||
        c.keywords.any((w) => _hasWord(text, w))) {
      return c.name;
    }
  }
  final merchant = kind == TransactionKind.expense
      ? merchantCategory(title)
      : null;
  return merchant != null && allowed(merchant) ? merchant : null;
}
