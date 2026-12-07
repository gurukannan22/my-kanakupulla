import 'gold_investment.dart';
import 'planned_payment.dart';

PaymentPreset? investmentFundingPreset(String icon) => switch (icon) {
  'rd' => PaymentPreset.rd,
  'fd' => PaymentPreset.fd,
  'invest' => PaymentPreset.sip,
  'gold' || 'digital-gold' => PaymentPreset.digitalGold,
  'gold-etf' => PaymentPreset.goldEtf,
  'jewellery' => PaymentPreset.jewellery,
  _ => null,
};

String? suggestedInvestmentName(
  String icon, {
  String bank = '',
  String jeweller = '',
}) {
  final gold = GoldInvestmentType.fromIcon(icon);
  final label = switch (icon) {
    'rd' => 'RD',
    'fd' => 'FD',
    'invest' => 'Investment',
    'gold' => 'Gold',
    _ => gold?.label,
  };
  if (label == null) return null;
  final provider = switch (icon) {
    'rd' || 'fd' => bank.trim(),
    'jewellery' => jeweller.trim(),
    _ => '',
  };
  return provider.isEmpty ? label : '$provider · $label';
}

class InvestmentFunding {
  const InvestmentFunding({
    required this.sourceId,
    required this.amountPaise,
    required this.dueDate,
    this.intervalMonths = 1,
    this.goalId,
  });

  final String sourceId;
  final String? goalId;
  final int amountPaise, intervalMonths;
  final DateTime dueDate;
}
