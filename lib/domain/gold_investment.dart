enum GoldInvestmentType {
  digital('digital-gold', 'Digital Gold'),
  physical('physical-gold', 'Physical Gold'),
  etf('gold-etf', 'Gold ETF'),
  // Keep the original persisted account type for existing jewellery plans.
  offlinePlan('jewellery', 'Offline Gold Plan');

  const GoldInvestmentType(this.icon, this.label);
  final String icon;
  final String label;

  static GoldInvestmentType? fromIcon(String icon) =>
      values.where((type) => type.icon == icon).firstOrNull;
}

class OfflineGoldPlanDetails {
  const OfflineGoldPlanDetails({
    this.jeweller = '',
    this.reference = '',
    this.scheme = '',
    this.planType = '',
    this.maturity,
  });

  final String jeweller, reference, scheme, planType;
  final DateTime? maturity;

  bool get isEmpty =>
      jeweller.trim().isEmpty &&
      reference.trim().isEmpty &&
      scheme.trim().isEmpty &&
      planType.trim().isEmpty &&
      maturity == null;

  Map<String, Object> toJson() => {
    if (jeweller.trim().isNotEmpty) 'jeweller': jeweller.trim(),
    if (scheme.trim().isNotEmpty) 'scheme': scheme.trim(),
    if (planType.trim().isNotEmpty) 'planType': planType.trim(),
    if (reference.trim().isNotEmpty) 'reference': reference.trim(),
    if (maturity case final date?)
      'maturity': DateTime(
        date.year,
        date.month,
        date.day,
      ).toIso8601String().split('T').first,
  };

  static OfflineGoldPlanDetails? fromJson(Object? value) {
    if (value is! Map) return null;
    final jeweller = value['jeweller'];
    final reference = value['reference'];
    final date = value['maturity'];
    final details = OfflineGoldPlanDetails(
      jeweller: jeweller is String ? jeweller : '',
      scheme: value['scheme'] is String ? value['scheme'] as String : '',
      planType: value['planType'] is String ? value['planType'] as String : '',
      reference: reference is String ? reference : '',
      maturity: date is String ? DateTime.tryParse(date) : null,
    );
    return details.isEmpty ? null : details;
  }
}
