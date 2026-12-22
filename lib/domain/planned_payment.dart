enum PaymentPreset {
  custom('Custom payment'),
  sip('SIP', monthly: true, transfer: true),
  rd('Recurring deposit (RD)', monthly: true, transfer: true),
  fd('Fixed deposit (FD)', transfer: true),
  digitalGold('Digital Gold', transfer: true),
  jewellery('Offline Gold Plan', monthly: true, transfer: true),
  mobile('Mobile recharge', category: 'Utilities'),
  ott('OTT subscription', monthly: true, category: 'Subscriptions'),
  subscription('Other subscription', monthly: true, category: 'Subscriptions'),
  gym('Gym membership', monthly: true, category: 'Health'),
  rent('Rent', monthly: true, category: 'Home'),
  utilities(
    'Utility bill',
    monthly: true,
    category: 'Utilities',
    variable: true,
  ),
  furniture('Furniture', category: 'Home'),
  electronics('Electronics', category: 'Shopping'),
  insurance('Insurance', category: 'Insurance'),
  refundableDeposit('Refundable deposit', transfer: true),
  creditCardEmi('Credit card EMI', monthly: true, transfer: true),
  instalment('Instalment', monthly: true),
  goldEtf('Gold ETF', monthly: true, transfer: true),
  investment('Investment contribution', transfer: true);

  const PaymentPreset(
    this.label, {
    this.monthly = false,
    this.transfer = false,
    this.variable = false,
    this.category,
  });

  final String label;
  final bool monthly, transfer, variable;
  final String? category;
}

class PlannedPayment {
  const PlannedPayment({
    this.preset = PaymentPreset.custom,
    this.everyDays = 0,
    this.paymentsLeft,
    this.endDate,
    this.variableAmount = false,
    this.linkedListId,
  });

  final PaymentPreset preset;
  final int everyDays;
  final int? paymentsLeft;
  final DateTime? endDate;
  final bool variableAmount;
  final String? linkedListId;

  bool get hasPlanConfirmationTerms =>
      preset != PaymentPreset.custom ||
      everyDays > 0 ||
      paymentsLeft != null ||
      endDate != null ||
      variableAmount;

  bool get isDefault =>
      !hasPlanConfirmationTerms &&
      (linkedListId == null || linkedListId!.isEmpty);

  PlannedPayment afterPayment() => PlannedPayment(
    preset: preset,
    everyDays: everyDays,
    endDate: endDate,
    paymentsLeft: paymentsLeft == null
        ? null
        : (paymentsLeft! - 1).clamp(0, paymentsLeft!),
    variableAmount: variableAmount,
    linkedListId: linkedListId,
  );

  Map<String, Object> toJson() => {
    'preset': preset.name,
    if (everyDays > 0) 'days': everyDays,
    'left': ?paymentsLeft,
    if (endDate != null) 'ends': endDate!.toIso8601String(),
    if (variableAmount) 'variable': true,
    if (linkedListId != null && linkedListId!.isNotEmpty)
      'linkedListId': linkedListId!,
  };

  static PlannedPayment fromJson(Object? value) {
    if (value is! Map) return const PlannedPayment();
    final days = value['days'], left = value['left'], ends = value['ends'];
    final listId = value['linkedListId'];
    return PlannedPayment(
      preset:
          PaymentPreset.values
              .where((p) => p.name == value['preset'])
              .firstOrNull ??
          PaymentPreset.custom,
      everyDays: days is int && days > 0 && days <= 3660 ? days : 0,
      paymentsLeft: left is int && left >= 0 && left <= 1200 ? left : null,
      endDate: ends is String ? DateTime.tryParse(ends) : null,
      variableAmount: value['variable'] == true,
      linkedListId: listId is String && listId.isNotEmpty ? listId : null,
    );
  }
}

DateTime paymentDay(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);
