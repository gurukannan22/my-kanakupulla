import 'planned_payment.dart';

/// A common service offered as a starting point. Prices are left out because
/// they change; the owner enters what they pay.
class TrackedService {
  const TrackedService(
    this.name,
    this.preset, {
    this.interval = 1,
    this.everyDays = 0,
    this.unit = '',
    this.words = '',
    this.domain = '',
    this.color,
  });

  final String name;
  final PaymentPreset preset;
  final int interval, everyDays;

  /// Counting unit for something that is used up.
  final String unit;

  /// Extra search words.
  final String words;

  /// The brand's own site, used only to find its logo. Empty for something
  /// that has no single brand, such as a gym.
  final String domain;

  /// Brand colour behind the initials until the logo is on the phone.
  final int? color;

  bool get isBrand => domain.isNotEmpty;

  /// Stable name of the brand, saved with a plan and used for its logo.
  String get key => name
      .toLowerCase()
      .replaceAll('+', ' plus')
      .replaceAll(RegExp('[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-|-$'), '');

  bool matches(String query) {
    final text = '$name ${preset.label} $words'.toLowerCase();
    return query
        .toLowerCase()
        .split(' ')
        .where((w) => w.isNotEmpty)
        .every(text.contains);
  }
}

const trackedServices = [
  TrackedService(
    'Netflix',
    PaymentPreset.ott,
    words: 'movies series',
    domain: 'netflix.com',
    color: 0xFFE50914,
  ),
  TrackedService(
    'Amazon Prime',
    PaymentPreset.membership,
    interval: 12,
    words: 'video shopping delivery',
    domain: 'primevideo.com',
    color: 0xFF0F79AF,
  ),
  TrackedService(
    'JioHotstar',
    PaymentPreset.ott,
    words: 'disney cricket',
    domain: 'hotstar.com',
    color: 0xFF1F2A6B,
  ),
  TrackedService(
    'YouTube Premium',
    PaymentPreset.ott,
    words: 'music google',
    domain: 'youtube.com',
    color: 0xFFE62117,
  ),
  TrackedService(
    'Spotify',
    PaymentPreset.ott,
    words: 'music songs',
    domain: 'spotify.com',
    color: 0xFF158A3E,
  ),
  TrackedService(
    'Apple Music',
    PaymentPreset.ott,
    words: 'songs',
    domain: 'music.apple.com',
    color: 0xFFD92C46,
  ),
  TrackedService(
    'SonyLIV',
    PaymentPreset.ott,
    words: 'sports',
    domain: 'sonyliv.com',
    color: 0xFF2B2B2B,
  ),
  TrackedService(
    'ZEE5',
    PaymentPreset.ott,
    words: 'tamil',
    domain: 'zee5.com',
    color: 0xFF6B21A8,
  ),
  TrackedService(
    'Sun NXT',
    PaymentPreset.ott,
    words: 'tamil',
    domain: 'sunnxt.com',
    color: 0xFFC2410C,
  ),
  TrackedService(
    'aha',
    PaymentPreset.ott,
    words: 'tamil telugu',
    domain: 'aha.video',
    color: 0xFFC2410C,
  ),
  TrackedService(
    'YouTube Music',
    PaymentPreset.ott,
    words: 'songs google',
    domain: 'music.youtube.com',
    color: 0xFFC4161C,
  ),
  TrackedService(
    'Apple TV',
    PaymentPreset.ott,
    words: 'movies series',
    domain: 'tv.apple.com',
    color: 0xFF2B2B2B,
  ),
  TrackedService(
    'Crunchyroll',
    PaymentPreset.ott,
    words: 'anime',
    domain: 'crunchyroll.com',
    color: 0xFFC2570C,
  ),
  TrackedService(
    'Audible',
    PaymentPreset.ott,
    words: 'books amazon',
    domain: 'audible.in',
    color: 0xFFB45309,
  ),
  TrackedService(
    'Claude',
    PaymentPreset.app,
    words: 'ai anthropic',
    domain: 'claude.ai',
    color: 0xFFB8583B,
  ),
  TrackedService(
    'ChatGPT',
    PaymentPreset.app,
    words: 'ai openai',
    domain: 'chatgpt.com',
    color: 0xFF0E7A5F,
  ),
  TrackedService(
    'Google One',
    PaymentPreset.app,
    words: 'storage drive gemini',
    domain: 'one.google.com',
    color: 0xFF3367D6,
  ),
  TrackedService(
    'Gemini',
    PaymentPreset.app,
    words: 'ai google',
    domain: 'gemini.google.com',
    color: 0xFF3367D6,
  ),
  TrackedService(
    'Notion',
    PaymentPreset.app,
    words: 'notes',
    domain: 'notion.com',
    color: 0xFF2B2B2B,
  ),
  TrackedService(
    'Adobe Acrobat',
    PaymentPreset.app,
    words: 'pdf',
    domain: 'adobe.com',
    color: 0xFFB30B00,
  ),
  TrackedService(
    'Dropbox',
    PaymentPreset.app,
    words: 'storage',
    domain: 'dropbox.com',
    color: 0xFF0061FE,
  ),
  TrackedService(
    'iCloud+',
    PaymentPreset.app,
    words: 'apple storage',
    domain: 'icloud.com',
    color: 0xFF2C7BE5,
  ),
  TrackedService(
    'Microsoft 365',
    PaymentPreset.app,
    words: 'office word excel',
    domain: 'office.com',
    color: 0xFFB7390E,
  ),
  TrackedService(
    'Canva',
    PaymentPreset.app,
    words: 'design',
    domain: 'canva.com',
    color: 0xFF6D3BD1,
  ),
  TrackedService(
    'GitHub',
    PaymentPreset.app,
    words: 'code copilot',
    domain: 'github.com',
    color: 0xFF24292F,
  ),
  TrackedService(
    'LinkedIn Premium',
    PaymentPreset.app,
    words: 'jobs',
    domain: 'linkedin.com',
    color: 0xFF0A66C2,
  ),
  TrackedService(
    'Swiggy One',
    PaymentPreset.membership,
    interval: 3,
    domain: 'swiggy.com',
    color: 0xFFC75300,
  ),
  TrackedService(
    'Zomato Gold',
    PaymentPreset.membership,
    interval: 3,
    domain: 'zomato.com',
    color: 0xFFCB202D,
  ),
  TrackedService('Gym', PaymentPreset.gym, words: 'fitness cult'),
  TrackedService(
    'Jio recharge',
    PaymentPreset.mobile,
    interval: 0,
    everyDays: 28,
    words: 'phone sim prepaid',
    domain: 'jio.com',
    color: 0xFF0A3AA8,
  ),
  TrackedService(
    'Airtel recharge',
    PaymentPreset.mobile,
    interval: 0,
    everyDays: 28,
    words: 'phone sim prepaid',
    domain: 'airtel.in',
    color: 0xFFD40000,
  ),
  TrackedService(
    'Vi recharge',
    PaymentPreset.mobile,
    interval: 0,
    everyDays: 28,
    words: 'vodafone idea phone sim prepaid',
    domain: 'myvi.in',
    color: 0xFFC8102E,
  ),
  TrackedService(
    'BSNL recharge',
    PaymentPreset.mobile,
    interval: 0,
    everyDays: 28,
    words: 'phone sim prepaid',
    domain: 'bsnl.co.in',
    color: 0xFF1B5AA6,
  ),
  TrackedService('Wi-Fi', PaymentPreset.internet, words: 'broadband fiber act'),
  TrackedService(
    'Tata Play',
    PaymentPreset.dth,
    words: 'tv dth sky',
    domain: 'tataplay.com',
    color: 0xFFA3127A,
  ),
  TrackedService('DTH', PaymentPreset.dth, words: 'tv tata play sun direct'),
  TrackedService(
    'Medicine',
    PaymentPreset.medicine,
    unit: 'tablets',
    words: 'tablet pill syrup insulin',
  ),
  TrackedService(
    'Vitamins',
    PaymentPreset.medicine,
    unit: 'tablets',
    words: 'supplement protein',
  ),
  TrackedService(
    'Water can',
    PaymentPreset.supply,
    unit: 'litres',
    words: 'drinking',
  ),
  TrackedService(
    'Gas cylinder',
    PaymentPreset.supply,
    unit: 'days',
    words: 'lpg cooking indane hp bharat',
  ),
  TrackedService(
    'Contact lenses',
    PaymentPreset.supply,
    unit: 'pairs',
    words: 'eye',
  ),
  TrackedService(
    'Pet food',
    PaymentPreset.supply,
    unit: 'kg',
    words: 'dog cat',
  ),
  TrackedService(
    'Health insurance',
    PaymentPreset.insurance,
    interval: 12,
    words: 'medical policy',
  ),
  TrackedService(
    'Life insurance',
    PaymentPreset.insurance,
    interval: 12,
    words: 'term lic policy',
  ),
  TrackedService(
    'Vehicle insurance',
    PaymentPreset.insurance,
    interval: 12,
    words: 'bike car policy',
  ),
  TrackedService(
    'Pollution certificate',
    PaymentPreset.document,
    interval: 12,
    words: 'puc bike car',
  ),
  TrackedService(
    'Driving licence',
    PaymentPreset.document,
    interval: 0,
    words: 'vehicle',
  ),
  TrackedService(
    'Passport',
    PaymentPreset.document,
    interval: 0,
    words: 'travel',
  ),
  TrackedService(
    'Rental agreement',
    PaymentPreset.document,
    interval: 0,
    words: 'house flat lease',
  ),
  TrackedService(
    'Domain name',
    PaymentPreset.document,
    interval: 12,
    words: 'website hosting',
  ),
];

final _servicesByKey = {for (final s in trackedServices) s.key: s};

/// The brand saved with a plan, or null when it is unknown to this version.
TrackedService? serviceByKey(String? key) => _servicesByKey[key];

/// The brand a name mentions, such as "Netflix family" or "JIO PREPAID". The
/// brand's whole name must be there, so a loose word never brings a wrong
/// logo.
TrackedService? serviceForTitle(String title) {
  final name = ' ${_plain(title)} ';
  TrackedService? best;
  var length = 0;
  for (final service in trackedServices) {
    if (!service.isBrand) continue;
    final words = _plain(service.name.replaceFirst(' recharge', ''));
    if (words.length > length && name.contains(' $words ')) {
      best = service;
      length = words.length;
    }
  }
  return best;
}

String _plain(String text) =>
    text.toLowerCase().replaceAll(RegExp('[^a-z0-9]+'), ' ').trim();

/// Longest logo link that is kept.
const maxLogoLink = 200;

/// Reads a typed website or image link as an https address, or null when it
/// is neither. A website keeps no path: `https://example.com`.
String? parseLogoLink(String text) {
  var value = text.trim();
  if (value.isEmpty || value.length > maxLogoLink) return null;
  if (!value.contains('://')) value = 'https://$value';
  final uri = Uri.tryParse(value);
  if (uri == null ||
      (uri.scheme != 'https' && uri.scheme != 'http') ||
      uri.userInfo.isNotEmpty ||
      uri.hasPort ||
      !RegExp(r'^([a-z0-9-]+\.)+[a-z][a-z0-9-]+$').hasMatch(uri.host)) {
    return null;
  }
  final link = uri.path.isEmpty || uri.path == '/'
      ? 'https://${uri.host}'
      : uri.replace(scheme: 'https').removeFragment().toString();
  return link.length > maxLogoLink ? null : link;
}
