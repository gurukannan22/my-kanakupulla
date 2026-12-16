/// Digital gold platforms and non-bank lenders that the pickers list, with
/// the site each logo comes from. Logos are fetched by the data layer; see
/// `financeProviderLogoUrl` in lib/data/bank_logo_sources.dart.
class FinanceProvider {
  const FinanceProvider(
    this.name,
    this.domain,
    this.group, {
    this.note = '',
    this.goldLoans = false,
  });

  /// The name saved on the account, as the lender or platform.
  final String name;

  /// The provider's own site, used only to look up its icon.
  final String domain;

  /// The picker section it appears under.
  final String group;

  /// One short line under the name: the vault behind a gold platform, or the
  /// main loans a lender gives.
  final String note;

  /// The lender gives loans against gold, so the gold pledge picker lists it.
  final bool goldLoans;
}

const digitalGoldPlatforms = [
  FinanceProvider(
    'SafeGold',
    'safegold.com',
    'Gold providers',
    note: 'Vaults with Brink’s',
  ),
  FinanceProvider('MMTC-PAMP', 'mmtcpamp.com', 'Gold providers'),
  FinanceProvider('Augmont', 'augmont.com', 'Gold providers'),
  FinanceProvider(
    'Amazon Pay Gold Vault',
    'amazon.in',
    'Payment apps',
    note: 'Gold from SafeGold',
  ),
  FinanceProvider(
    'PhonePe',
    'phonepe.com',
    'Payment apps',
    note: 'Gold from SafeGold or MMTC-PAMP',
  ),
  FinanceProvider(
    'Google Pay Gold Locker',
    'pay.google.com',
    'Payment apps',
    note: 'Gold from MMTC-PAMP',
  ),
  FinanceProvider(
    'Paytm Gold',
    'paytm.com',
    'Payment apps',
    note: 'Gold from MMTC-PAMP or SafeGold',
  ),
  FinanceProvider(
    'JioFinance',
    'jiofinance.in',
    'Payment apps',
    note: 'Gold from SafeGold',
  ),
  FinanceProvider(
    'BharatPe',
    'bharatpe.com',
    'Payment apps',
    note: 'Gold from SafeGold',
  ),
  FinanceProvider(
    'Jar',
    'myjar.app',
    'Gold savings apps',
    note: 'Gold from SafeGold',
  ),
  FinanceProvider(
    'Aura Gold',
    'auragold.in',
    'Gold savings apps',
    note: 'Gold from SafeGold or Augmont',
  ),
  FinanceProvider(
    'Gullak',
    'gullak.money',
    'Gold savings apps',
    note: 'Gold from Augmont',
  ),
  FinanceProvider(
    'Fiydaa',
    'fiydaa.in',
    'Gold savings apps',
    note: 'Gold from Augmont',
  ),
  FinanceProvider(
    'Spare8',
    'spare8.com',
    'Gold savings apps',
    note: 'Gold from Augmont',
  ),
  FinanceProvider(
    'Stoex',
    'stoex.in',
    'Gold savings apps',
    note: 'Gold from MMTC-PAMP',
  ),
  FinanceProvider(
    'Fello',
    'fello.in',
    'Gold savings apps',
    note: 'Gold from Augmont',
  ),
  FinanceProvider(
    'DigiGold',
    'digigold.com',
    'Gold savings apps',
    note: 'Vaults with Sequel',
  ),
  FinanceProvider(
    'Groww',
    'groww.in',
    'Investing apps',
    note: 'Gold from Augmont',
  ),
  FinanceProvider(
    'Jupiter',
    'jupiter.money',
    'Investing apps',
    note: 'Gold from MMTC-PAMP',
  ),
  FinanceProvider(
    'CRED',
    'cred.club',
    'Investing apps',
    note: 'Gold from SafeGold',
  ),
  FinanceProvider(
    'Freo',
    'freo.money',
    'Investing apps',
    note: 'Gold from Augmont',
  ),
  FinanceProvider(
    'KreditBee',
    'kreditbee.in',
    'Investing apps',
    note: 'Gold from SafeGold',
  ),
  FinanceProvider(
    'Tanishq',
    'tanishq.co.in',
    'Jewellers',
    note: 'Gold from SafeGold',
  ),
  FinanceProvider(
    'CaratLane',
    'caratlane.com',
    'Jewellers',
    note: 'Gold from SafeGold',
  ),
  FinanceProvider(
    'BlueStone',
    'bluestone.com',
    'Jewellers',
    note: 'Gold from SafeGold',
  ),
  FinanceProvider(
    'Jos Alukkas',
    'josalukkas.com',
    'Jewellers',
    note: 'Gold from Augmont',
  ),
];

const _gold = 'Gold loan companies';
const _finance = 'Finance companies';
const _housing = 'Housing finance';
const _digital = 'Digital lenders';
const _business = 'Business lenders';

/// Non-bank lenders, listed after the banks in the loan pickers. Names that
/// were in the earlier list are kept, so saved loans still match.
const privateLenders = [
  FinanceProvider(
    'Muthoot Finance',
    'muthootfinance.com',
    _gold,
    note: 'Gold, personal, home, business',
    goldLoans: true,
  ),
  FinanceProvider(
    'Muthoot FinCorp',
    'muthootfincorp.com',
    _gold,
    note: 'Gold, business, two-wheeler, car, home',
    goldLoans: true,
  ),
  FinanceProvider(
    'Manappuram Finance',
    'manappuram.com',
    _gold,
    note: 'Gold, home, vehicle, property',
    goldLoans: true,
  ),
  FinanceProvider(
    'IIFL Finance',
    'iifl.com',
    _gold,
    note: 'Gold, personal, business, home, property',
    goldLoans: true,
  ),
  FinanceProvider(
    'Bajaj Finance',
    'bajajfinserv.in',
    _finance,
    note: 'Personal, business, EMI, property, gold',
    goldLoans: true,
  ),
  FinanceProvider(
    'Tata Capital',
    'tatacapital.com',
    _finance,
    note: 'Personal, home, business, car, two-wheeler',
  ),
  FinanceProvider(
    'Shriram Finance',
    'shriramfinance.in',
    _finance,
    note: 'Personal, vehicle, two-wheeler, gold, business',
    goldLoans: true,
  ),
  FinanceProvider(
    'Cholamandalam Finance',
    'cholamandalam.com',
    _finance,
    note: 'Vehicle, home, property, personal, gold',
    goldLoans: true,
  ),
  FinanceProvider(
    'Mahindra Finance',
    'mahindrafinance.com',
    _finance,
    note: 'Car, tractor, personal, business',
  ),
  FinanceProvider(
    'HDB Financial Services',
    'hdbfs.com',
    _finance,
    note: 'Personal, business, EMI, gold, auto',
    goldLoans: true,
  ),
  FinanceProvider(
    'L&T Finance',
    'ltfs.com',
    _finance,
    note: 'Personal, two-wheeler, home, business',
  ),
  FinanceProvider(
    'Sundaram Finance',
    'sundaramfinance.in',
    _finance,
    note: 'Car, commercial vehicle, home',
  ),
  FinanceProvider(
    'Hero FinCorp',
    'herofincorp.com',
    _finance,
    note: 'Two-wheeler, personal, car, business',
  ),
  FinanceProvider(
    'Aditya Birla Capital',
    'adityabirlacapital.com',
    _finance,
    note: 'Personal, business, home, property',
  ),
  FinanceProvider(
    'SMFG India Credit',
    'smfgindiacredit.com',
    _finance,
    note: 'Personal, business, two-wheeler, home',
  ),
  FinanceProvider(
    'Piramal Finance',
    'piramalfinance.com',
    _finance,
    note: 'Personal, home, business, car',
  ),
  FinanceProvider(
    'Poonawalla Fincorp',
    'poonawallafincorp.com',
    _finance,
    note: 'Personal, business, EMI, gold, car',
    goldLoans: true,
  ),
  FinanceProvider(
    'TVS Credit',
    'tvscredit.com',
    _finance,
    note: 'Two-wheeler, car, EMI, personal',
  ),
  FinanceProvider(
    'Bajaj Housing Finance',
    'bajajhousingfinance.in',
    _housing,
    note: 'Home, property, balance transfer',
  ),
  FinanceProvider(
    'LIC Housing Finance',
    'lichousing.com',
    _housing,
    note: 'Home, property',
  ),
  FinanceProvider(
    'PNB Housing Finance',
    'pnbhousing.com',
    _housing,
    note: 'Home, property, home improvement',
  ),
  FinanceProvider(
    'Aadhar Housing Finance',
    'aadharhousing.com',
    _housing,
    note: 'Home, plot and construction, property',
  ),
  FinanceProvider(
    'Home First Finance',
    'homefirstindia.com',
    _housing,
    note: 'Home, construction, property',
  ),
  FinanceProvider('Navi', 'navi.com', _digital, note: 'Personal, home'),
  FinanceProvider(
    'KreditBee',
    'kreditbee.in',
    _digital,
    note: 'Personal, flexi, business',
  ),
  FinanceProvider(
    'Moneyview',
    'moneyview.in',
    _digital,
    note: 'Personal, property, home',
  ),
  FinanceProvider(
    'Fibe',
    'fibe.in',
    _digital,
    note: 'Personal, salary advance, health, education',
  ),
  FinanceProvider(
    'Kissht',
    'kissht.com',
    _digital,
    note: 'Personal, credit line, business',
  ),
  FinanceProvider(
    'Stashfin',
    'stashfin.com',
    _digital,
    note: 'Personal, credit line',
  ),
  FinanceProvider(
    'CASHe',
    'cashe.co.in',
    _digital,
    note: 'Short-term personal, credit line',
  ),
  FinanceProvider(
    'InCred Finance',
    'incred.com',
    _digital,
    note: 'Personal, education, business, property',
  ),
  FinanceProvider(
    'LoanTap',
    'loantap.in',
    _digital,
    note: 'Personal, EMI-free, overdraft',
  ),
  FinanceProvider(
    'Home Credit India',
    'homecredit.co.in',
    _digital,
    note: 'EMI, personal',
  ),
  FinanceProvider(
    'Credit Saison India',
    'creditsaison.in',
    _digital,
    note: 'Personal, business',
  ),
  FinanceProvider(
    'FlexiLoans',
    'flexiloans.com',
    _business,
    note: 'Business, working capital, credit line',
  ),
  FinanceProvider(
    'Lendingkart',
    'lendingkart.com',
    _business,
    note: 'Working capital, business',
  ),
];

/// Lender names, kept for callers that only need the names.
final loanLenders = [for (final lender in privateLenders) lender.name];

/// Lenders that give loans against gold, specialists first.
final goldLoanLenders = [
  for (final lender in privateLenders)
    if (lender.goldLoans) lender,
];

/// Providers in the order given, grouped by [FinanceProvider.group].
Map<String, List<FinanceProvider>> groupProviders(
  Iterable<FinanceProvider> providers,
) {
  final groups = <String, List<FinanceProvider>>{};
  for (final provider in providers) {
    (groups[provider.group] ??= []).add(provider);
  }
  return groups;
}

/// The same key `bankSlug` gives: lower case, `&` as "and", and other
/// punctuation as hyphens.
String providerKey(String name) => name
    .toLowerCase()
    .replaceAll('&', 'and')
    .replaceAll(RegExp('[^a-z0-9]+'), '-')
    .replaceAll(RegExp(r'^-|-$'), '');

/// Site for each provider's icon, keyed by [providerKey].
final financeProviderDomains = {
  for (final provider in [...digitalGoldPlatforms, ...privateLenders])
    providerKey(provider.name): provider.domain,
};

/// The note for a provider name, if it is in either list.
String? financeProviderNote(String name) => [
  ...digitalGoldPlatforms,
  ...privateLenders,
].where((p) => p.name == name).firstOrNull?.note;

/// Short labels for the category chips above each picker list.
const _sectionLabels = {
  'Public sector banks': 'Public banks',
  'Private sector banks': 'Private banks',
  'Small finance banks': 'Small finance',
  'Payments banks': 'Payments banks',
  'Foreign banks': 'Foreign banks',
  'Gold loan companies': 'Gold loan',
  'Gold loan lenders': 'Gold loan',
  'Finance companies': 'Finance companies',
  'Housing finance': 'Housing',
  'Digital lenders': 'Digital lenders',
  'Business lenders': 'Business',
  'Gold providers': 'Gold providers',
  'Payment apps': 'Payment apps',
  'Gold savings apps': 'Savings apps',
  'Investing apps': 'Investing apps',
  'Jewellers': 'Jewellers',
};

/// The chip a picker group sits under.
String providerSection(String group) => _sectionLabels[group] ?? group;

/// What a shared provider is, as stored in the `provider_directory` table.
enum ProviderKind {
  bank('bank', 'bank'),
  lender('lender', 'lender'),
  digitalGold('digital-gold', 'gold platform'),
  card('card', 'card');

  const ProviderKind(this.id, this.noun);
  final String id;
  final String noun;

  static ProviderKind? fromId(String? id) =>
      values.where((kind) => kind.id == id).firstOrNull;

  /// The picker groups a suggestion can go under.
  List<String> get categories => switch (this) {
    bank => const [
      'Public sector banks',
      'Private sector banks',
      'Small finance banks',
      'Payments banks',
      'Foreign banks',
      'Co-operative and rural banks',
    ],
    lender => [...groupProviders(privateLenders).keys],
    digitalGold => [...groupProviders(digitalGoldPlatforms).keys],
    card => const [],
  };
}

/// A provider someone added for everyone. Others see it after review; the
/// person who suggested it sees it at once, marked [pending].
class SharedProvider {
  const SharedProvider({
    required this.kind,
    required this.name,
    this.category,
    this.parent,
    this.website,
    this.logoUrl,
    this.pending = false,
  });

  final ProviderKind kind;
  final String name;

  /// The picker group, one of [ProviderKind.categories].
  final String? category;

  /// For a card, the bank that issues it.
  final String? parent;

  /// The provider's domain, such as `example.in`, for its site icon.
  final String? website;

  /// An https image to show instead of the site icon (card face for cards).
  final String? logoUrl;
  final bool pending;
}

/// The domain in a typed website, such as `example.in` from
/// `https://www.example.in/loans`; null when it is not a web address.
String? websiteDomain(String input) {
  var text = input.trim().toLowerCase();
  if (text.isEmpty) return null;
  text = text.replaceFirst(RegExp(r'^https?://'), '');
  text = text.split(RegExp(r'[/?#]')).first.replaceFirst(RegExp(r':\d+$'), '');
  text = text.replaceFirst(RegExp(r'^www\.'), '');
  final valid = RegExp(
    r'^(?:[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?\.)+[a-z]{2,24}$',
  );
  return valid.hasMatch(text) && text.length <= 253 ? text : null;
}

/// The first problem with a suggestion, or null when it can be sent.
String? checkProviderSuggestion({
  required ProviderKind kind,
  required String name,
  String website = '',
  String logoUrl = '',
  String parent = '',
}) {
  final trimmed = name.trim();
  if (trimmed.length < 2) return 'Type the ${kind.noun}’s name';
  if (trimmed.length > 80) return 'Keep the name under 80 characters';
  if (kind == ProviderKind.card && parent.trim().isEmpty) {
    return 'Choose the bank that issues it';
  }
  if (website.trim().isNotEmpty && websiteDomain(website) == null) {
    return 'Type a website like example.in';
  }
  final logo = logoUrl.trim();
  if (logo.isNotEmpty) {
    final uri = Uri.tryParse(logo);
    if (uri == null || uri.scheme != 'https' || uri.host.isEmpty) {
      return 'Logo link must start with https://';
    }
    if (logo.length > 500) return 'Logo link is too long';
  }
  return null;
}

/// Shared providers of [kinds] that are not already in the built-in lists.
List<SharedProvider> newSharedProviders(
  Iterable<SharedProvider> shared,
  Set<ProviderKind> kinds,
  Set<String> known,
) {
  final seen = {for (final name in known) providerKey(name)};
  return [
    for (final provider in shared)
      if (kinds.contains(provider.kind) && seen.add(providerKey(provider.name)))
        provider,
  ];
}
