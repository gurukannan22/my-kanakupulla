import 'supply_stock.dart';
import 'tracked_services.dart';

enum PaymentPreset {
  custom('Custom payment'),
  sip('SIP', monthly: true, transfer: true),
  rd('Recurring deposit (RD)', monthly: true, transfer: true),
  fd('Fixed deposit (FD)', transfer: true),
  digitalGold('Digital Gold', transfer: true),
  jewellery('Offline Gold Plan', monthly: true, transfer: true),
  mobile('Mobile recharge', category: 'Mobile & internet'),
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
  investment('Investment contribution', transfer: true),
  app('App or AI subscription', monthly: true, category: 'Subscriptions'),
  membership('Membership', category: 'Subscriptions'),
  dth('DTH recharge', monthly: true, category: 'Mobile & internet'),
  internet('Wi-Fi or broadband', monthly: true, category: 'Mobile & internet'),
  document('Document or licence', category: 'Documents & fees'),
  medicine('Medicine', category: 'Health'),
  supply('Daily supply', category: 'Groceries');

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

  /// Prepaid validity runs from the day of payment once the old one has ended.
  bool get startsWhenPaid =>
      this == PaymentPreset.mobile || this == PaymentPreset.dth;
}

class PlannedPayment {
  const PlannedPayment({
    this.preset = PaymentPreset.custom,
    this.everyDays = 0,
    this.paymentsLeft,
    this.endDate,
    this.variableAmount = false,
    this.linkedListId,
    this.autoPay = false,
    this.remindDays,
    this.dateUnknown = false,
    this.stock,
    this.service,
    this.logoUrl,
  });

  final PaymentPreset preset;
  final int everyDays;
  final int? paymentsLeft;
  final DateTime? endDate;
  final bool variableAmount;
  final String? linkedListId;

  /// The bank or card is charged without the owner doing anything.
  final bool autoPay;

  /// Days before the date to remind. Null leaves the reminder off.
  final int? remindDays;

  /// The renewal date is not known yet. The plan is kept closed until it is
  /// set, so it stays out of forecasts and automatic recording.
  final bool dateUnknown;

  /// Quantity on hand for something that is used up, such as medicine.
  final SupplyStock? stock;

  /// The brand picked from the catalogue, by [TrackedService.key]. It keeps
  /// the logo when the owner renames the plan.
  final String? service;

  /// A website or image link the owner gave for the logo.
  final String? logoUrl;

  bool get hasPlanConfirmationTerms =>
      preset != PaymentPreset.custom ||
      everyDays > 0 ||
      paymentsLeft != null ||
      endDate != null ||
      variableAmount;

  bool get isDefault =>
      !hasPlanConfirmationTerms &&
      !autoPay &&
      remindDays == null &&
      !dateUnknown &&
      stock == null &&
      service == null &&
      logoUrl == null &&
      (linkedListId == null || linkedListId!.isEmpty);

  PlannedPayment copyWith({
    int? paymentsLeft,
    bool? dateUnknown,
    SupplyStock? stock,
  }) => PlannedPayment(
    preset: preset,
    everyDays: everyDays,
    endDate: endDate,
    paymentsLeft: paymentsLeft ?? this.paymentsLeft,
    variableAmount: variableAmount,
    linkedListId: linkedListId,
    autoPay: autoPay,
    remindDays: remindDays,
    dateUnknown: dateUnknown ?? this.dateUnknown,
    stock: stock ?? this.stock,
    service: service,
    logoUrl: logoUrl,
  );

  PlannedPayment afterPayment() => copyWith(
    paymentsLeft: paymentsLeft == null
        ? null
        : (paymentsLeft! - 1).clamp(0, paymentsLeft!),
  );

  Map<String, Object> toJson() => {
    'preset': preset.name,
    if (everyDays > 0) 'days': everyDays,
    'left': ?paymentsLeft,
    if (endDate != null) 'ends': endDate!.toIso8601String(),
    if (variableAmount) 'variable': true,
    if (linkedListId != null && linkedListId!.isNotEmpty)
      'linkedListId': linkedListId!,
    if (autoPay) 'auto': true,
    'remind': ?remindDays,
    if (dateUnknown) 'noDate': true,
    if (stock != null) 'stock': stock!.toJson(),
    'service': ?service,
    'logo': ?logoUrl,
  };

  static PlannedPayment fromJson(Object? value) {
    if (value is! Map) return const PlannedPayment();
    final days = value['days'], left = value['left'], ends = value['ends'];
    final listId = value['linkedListId'], remind = value['remind'];
    final service = value['service'], logo = value['logo'];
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
      autoPay: value['auto'] == true,
      remindDays: remind is int && remind >= 0 && remind <= 90 ? remind : null,
      dateUnknown: value['noDate'] == true,
      stock: SupplyStock.fromJson(value['stock']),
      service: service is String && service.isNotEmpty && service.length <= 40
          ? service
          : null,
      logoUrl: logo is String ? parseLogoLink(logo) : null,
    );
  }
}

DateTime paymentDay(DateTime date) =>
    DateTime.utc(date.year, date.month, date.day);
