/// Card networks offered when adding a card. Stored as these labels, so
/// keep existing ones unchanged.
const cardNetworks = [
  'Visa',
  'Mastercard',
  'RuPay',
  'Amex',
  'Diners Club',
  'Maestro',
  'JCB',
  'Discover',
  'UnionPay',
];

/// Logo key for a card network or UPI, or null when there is no logo.
String? paymentNetworkKey(String? name) =>
    switch (name?.trim().toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '')) {
      'visa' => 'visa',
      'mastercard' || 'mc' => 'mastercard',
      'rupay' => 'rupay',
      'amex' || 'americanexpress' => 'amex',
      'diners' || 'dinersclub' || 'dinersclubinternational' => 'diners',
      'maestro' => 'maestro',
      'jcb' => 'jcb',
      'discover' => 'discover',
      'unionpay' || 'chinaunionpay' => 'unionpay',
      'upi' => 'upi',
      _ => null,
    };

const cardCoBrands = [
  'Amazon Pay',
  'Flipkart',
  'Swiggy',
  'Tata Neu',
  'Airtel',
  'Zomato',
  'MakeMyTrip',
  'Ixigo',
  'Myntra',
  'IRCTC',
  'BPCL',
  'IndianOil',
  'PhonePe',
  'Paytm',
  'Pixel',
];

String? inferCardCoBrand(String cardName) {
  final normalized = cardName
      .toLowerCase()
      .replaceAll(RegExp('[^a-z0-9]+'), ' ')
      .trim();
  if (normalized.isEmpty) return null;
  for (final brand in cardCoBrands) {
    final pattern = brand
        .toLowerCase()
        .replaceAll(RegExp('[^a-z0-9]+'), ' ')
        .trim();
    if (normalized.contains(pattern)) return brand;
  }
  return null;
}

String? normalizeLastFour(String? raw) {
  if (raw == null) return null;
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return null;
  return RegExp(r'^\d{4}$').hasMatch(trimmed) ? trimmed : null;
}

String cardNetworkShortLabel(String network) => switch (network) {
  'Mastercard' => 'MC',
  'Diners Club' => 'Diners',
  _ => network,
};

/// Optional card settings, not part of the double-entry ledger.
class CardDetails {
  const CardDetails({
    this.limitPaise,
    this.providerBank,
    this.coBrand,
    this.catalogueCard,
    this.network,
    this.lastFour,
    this.colorValue,
    this.billingDay,
    this.paymentDue,
    this.lowAvailablePaise,
    this.showAvailableFirst = false,
  });

  final int? limitPaise;
  final String? providerBank;
  final String? coBrand;
  final String? catalogueCard;
  final String? network;
  final String? lastFour;
  final int? colorValue;
  final int? billingDay;
  final DateTime? paymentDue;
  final int? lowAvailablePaise;
  final bool showAvailableFirst;

  int owedPaise(int signedBalance) => signedBalance < 0 ? -signedBalance : 0;

  /// An estimate against the stated limit; extra payments don't raise the
  /// limit here, and over-limit debt remains visible under Amount owed.
  int? availablePaise(int signedBalance) {
    final limit = limitPaise;
    if (limit == null) return null;
    final remaining = limit - owedPaise(signedBalance);
    return remaining < 0 ? 0 : remaining;
  }

  bool isLowAvailable(int signedBalance) {
    final threshold = lowAvailablePaise;
    final available = availablePaise(signedBalance);
    return threshold != null && available != null && available <= threshold;
  }

  Map<String, Object?> toJson() => {
    if (limitPaise != null) 'limit': limitPaise,
    if (providerBank != null) 'providerBank': providerBank,
    if (coBrand != null) 'coBrand': coBrand,
    if (catalogueCard != null) 'catalogueCard': catalogueCard,
    if (network != null) 'network': network,
    if (lastFour != null) 'lastFour': lastFour,
    if (colorValue != null) 'color': colorValue,
    if (billingDay != null) 'billingDay': billingDay,
    if (paymentDue case final date?) 'due': _dateString(date),
    if (lowAvailablePaise != null) 'low': lowAvailablePaise,
    if (showAvailableFirst) 'availableFirst': true,
  };

  static String _dateString(DateTime date) => DateTime(
    date.year,
    date.month,
    date.day,
  ).toIso8601String().split('T').first;

  static CardDetails? fromJson(Object? json) {
    if (json is! Map) return null;
    int? amount(String key, {int minimum = 0}) {
      final value = json[key];
      return value is int && value >= minimum ? value : null;
    }

    String? text(String key) {
      final value = json[key];
      return value is String && value.trim().isNotEmpty ? value.trim() : null;
    }

    DateTime? date(String key) {
      final value = json[key];
      return value is String ? DateTime.tryParse(value) : null;
    }

    final bank = text('providerBank');
    final day = amount('billingDay', minimum: 1);
    return CardDetails(
      limitPaise: amount('limit', minimum: 1),
      providerBank: bank,
      coBrand: text('coBrand'),
      catalogueCard: text('catalogueCard'),
      network: text('network'),
      lastFour: normalizeLastFour(text('lastFour')),
      colorValue: (json['color'] as num?)?.toInt(),
      billingDay: day != null && day <= 31 ? day : null,
      paymentDue: date('due'),
      lowAvailablePaise: amount('low'),
      showAvailableFirst: json['availableFirst'] == true,
    );
  }
}

enum AccountRecordRange {
  week('7D'),
  month('30D'),
  quarter('12W'),
  halfYear('6M'),
  year('1Y'),
  all('All');

  const AccountRecordRange(this.label);
  final String label;

  /// Filters use local calendar dates, not 24-hour durations. Month-based
  /// ranges clamp at month-end; future-dated entries are shown in All only.
  bool includes(DateTime timestamp, DateTime reference) {
    if (this == all) return true;
    final now = reference.toLocal();
    final end = DateTime(now.year, now.month, now.day);
    final local = timestamp.toLocal();
    final date = DateTime(local.year, local.month, local.day);
    return !date.isBefore(startDate(end)) && !date.isAfter(end);
  }

  DateTime startDate(DateTime reference) {
    final now = reference.toLocal();
    final end = DateTime(now.year, now.month, now.day);
    return switch (this) {
      week => DateTime(end.year, end.month, end.day - 6),
      month => DateTime(end.year, end.month, end.day - 29),
      quarter => DateTime(end.year, end.month, end.day - 83),
      halfYear => _monthsBefore(end, 6),
      year => _monthsBefore(end, 12),
      all => end,
    };
  }

  static DateTime _monthsBefore(DateTime date, int months) {
    final month = DateTime(date.year, date.month - months);
    final days = DateTime(month.year, month.month + 1, 0).day;
    return DateTime(
      month.year,
      month.month,
      date.day <= days ? date.day : days,
    );
  }
}
