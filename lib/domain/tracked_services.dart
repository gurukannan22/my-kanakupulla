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
  });

  final String name;
  final PaymentPreset preset;
  final int interval, everyDays;

  /// Counting unit for something that is used up.
  final String unit;

  /// Extra search words.
  final String words;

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
  TrackedService('Netflix', PaymentPreset.ott, words: 'movies series'),
  TrackedService(
    'Amazon Prime',
    PaymentPreset.membership,
    interval: 12,
    words: 'video shopping delivery',
  ),
  TrackedService('JioHotstar', PaymentPreset.ott, words: 'disney cricket'),
  TrackedService('YouTube Premium', PaymentPreset.ott, words: 'music google'),
  TrackedService('Spotify', PaymentPreset.ott, words: 'music songs'),
  TrackedService('Apple Music', PaymentPreset.ott, words: 'songs'),
  TrackedService('SonyLIV', PaymentPreset.ott, words: 'sports'),
  TrackedService('ZEE5', PaymentPreset.ott, words: 'tamil'),
  TrackedService('Sun NXT', PaymentPreset.ott, words: 'tamil'),
  TrackedService('aha', PaymentPreset.ott, words: 'tamil telugu'),
  TrackedService('Claude', PaymentPreset.app, words: 'ai anthropic'),
  TrackedService('ChatGPT', PaymentPreset.app, words: 'ai openai'),
  TrackedService(
    'Google One',
    PaymentPreset.app,
    words: 'storage drive gemini',
  ),
  TrackedService('iCloud+', PaymentPreset.app, words: 'apple storage'),
  TrackedService(
    'Microsoft 365',
    PaymentPreset.app,
    words: 'office word excel',
  ),
  TrackedService('Canva', PaymentPreset.app, words: 'design'),
  TrackedService('GitHub', PaymentPreset.app, words: 'code copilot'),
  TrackedService('LinkedIn Premium', PaymentPreset.app, words: 'jobs'),
  TrackedService('Swiggy One', PaymentPreset.membership, interval: 3),
  TrackedService('Zomato Gold', PaymentPreset.membership, interval: 3),
  TrackedService('Gym', PaymentPreset.gym, words: 'fitness cult'),
  TrackedService(
    'Jio recharge',
    PaymentPreset.mobile,
    interval: 0,
    everyDays: 28,
    words: 'phone sim prepaid',
  ),
  TrackedService(
    'Airtel recharge',
    PaymentPreset.mobile,
    interval: 0,
    everyDays: 28,
    words: 'phone sim prepaid',
  ),
  TrackedService(
    'Vi recharge',
    PaymentPreset.mobile,
    interval: 0,
    everyDays: 28,
    words: 'vodafone idea phone sim prepaid',
  ),
  TrackedService(
    'BSNL recharge',
    PaymentPreset.mobile,
    interval: 0,
    everyDays: 28,
    words: 'phone sim prepaid',
  ),
  TrackedService('Wi-Fi', PaymentPreset.internet, words: 'broadband fiber act'),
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
