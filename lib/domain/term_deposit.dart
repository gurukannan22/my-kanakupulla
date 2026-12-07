enum TermDepositType {
  recurring('rd', 'Recurring deposit (RD)'),
  fixed('fd', 'Fixed deposit (FD)');

  const TermDepositType(this.icon, this.label);
  final String icon;
  final String label;

  static TermDepositType? fromIcon(String icon) =>
      values.where((type) => type.icon == icon).firstOrNull;
}

class DepositTerms {
  const DepositTerms({this.maturity, this.annualRateBasisPoints});

  final DateTime? maturity;

  /// Hundredths of one percentage point. For example, 7.25% is 725.
  final int? annualRateBasisPoints;
}

/// Straight-line estimate on recorded principal, rounded to the nearest paisa.
int simpleDepositInterestPaise(
  int principalPaise,
  int rateBasisPoints,
  int days,
) {
  if (principalPaise <= 0 || rateBasisPoints <= 0 || days <= 0) return 0;
  final numerator =
      BigInt.from(principalPaise) *
      BigInt.from(rateBasisPoints) *
      BigInt.from(days);
  final denominator = BigInt.from(3650000);
  return ((numerator + denominator ~/ BigInt.two) ~/ denominator).toInt();
}
