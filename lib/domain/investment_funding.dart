import 'gold_investment.dart';
import 'planned_payment.dart';
import 'ledger.dart';
import 'investment_product.dart';

PaymentPreset? investmentFundingPreset(
  String icon, {
  InvestmentProduct? product,
}) => switch (icon) {
  'rd' => PaymentPreset.rd,
  'fd' => PaymentPreset.fd,
  'invest'
      when product != null &&
          product != InvestmentProduct.mutualFund &&
          product != InvestmentProduct.elss =>
    PaymentPreset.investment,
  'invest' => PaymentPreset.sip,
  'gold' || 'digital-gold' => PaymentPreset.digitalGold,
  'physical-gold' => PaymentPreset.investment,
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
    'rd' || 'fd' || 'digital-gold' => bank.trim(),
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
    this.paidCount = 0,
  });

  final String sourceId;
  final String? goalId;
  final int amountPaise, intervalMonths;

  /// The first payment, which can be in the past.
  final DateTime dueDate;

  /// Payments since [dueDate] that the opening balance already holds.
  final int paidCount;
}

/// Eligibility shared by plan creation, editing and posting.
bool acceptsPaymentSource(
  LedgerAccount source,
  PaymentPreset preset, {
  LedgerAccount? destination,
  String? depositBank,
}) {
  if (source.id == destination?.id) return false;
  final deposit =
      preset == PaymentPreset.fd ||
      preset == PaymentPreset.rd ||
      destination?.termDepositType != null;
  if (deposit) {
    if (source.kind != AccountKind.asset || source.icon != 'bank') return false;
    final bank = (depositBank ?? destination?.bankDetails?.bankName ?? '')
        .trim()
        .toLowerCase();
    return bank.isEmpty ||
        (source.bankDetails?.bankName ?? source.name).trim().toLowerCase() ==
            bank;
  }
  if (source.kind == AccountKind.liability) {
    return source.icon == 'card';
  }
  return source.kind == AccountKind.asset &&
      (!preset.transfer || source.icon != 'jewellery');
}
