/// A dealer's price for one gram of 24K gold, in paise and before GST.
class GoldPrice {
  const GoldPrice({
    required this.buyPaise,
    required this.sellPaise,
    required this.at,
    required this.source,
  });

  /// What a gram costs, and what the dealer pays for one.
  final int buyPaise, sellPaise;
  final DateTime at;

  /// Whose price this is. Another seller's price differs.
  final String source;

  /// The price of [weightMg] of 24K gold with 3% GST, rounded up.
  int costOf(int weightMg) => (weightMg * buyPaise * 103 + 99999) ~/ 100000;

  /// The weight that [paise] buys with 3% GST, rounded down.
  int weightFor(int paise) => paise * 100000 ~/ (buyPaise * 103);
}

/// How pure gold is, in parts of 24.
enum GoldPurity {
  k24(24, '24K'),
  k22(22, '22K'),
  k18(18, '18K');

  const GoldPurity(this.karat, this.label);
  final int karat;
  final String label;

  static GoldPurity? fromKarat(Object? karat) =>
      values.where((purity) => purity.karat == karat).firstOrNull;
}

/// How much gold an account holds.
class GoldHolding {
  const GoldHolding(
    this.weightMg, [
    this.purity = GoldPurity.k24,
    this.movedPaise = 0,
  ]) : assert(weightMg > 0);
  final int weightMg;
  final GoldPurity purity;

  /// The money recorded in and out of the account when the weight was saved.
  /// A different sum later means gold was bought or sold since.
  final int movedPaise;

  /// What the gold alone would sell for, without making charges or stones.
  int worthAt(GoldPrice price) {
    const whole = 24 * 1000;
    return (weightMg * purity.karat * price.sellPaise + whole ~/ 2) ~/ whole;
  }

  Map<String, Object> toJson() => {
    'mg': weightMg,
    'karat': purity.karat,
    if (movedPaise != 0) 'moved': movedPaise,
  };

  static GoldHolding? fromJson(Object? value) {
    if (value is! Map) return null;
    final weight = value['mg'], purity = GoldPurity.fromKarat(value['karat']);
    final moved = value['moved'];
    return weight is int && weight > 0 && purity != null
        ? GoldHolding(weight, purity, moved is int ? moved : 0)
        : null;
  }
}
