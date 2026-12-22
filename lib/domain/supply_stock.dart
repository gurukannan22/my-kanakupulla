/// Quantity on hand for something that is used up every day.
///
/// Quantities are kept in thousandths so half tablets and part litres stay
/// exact.
class SupplyStock {
  const SupplyStock({
    required this.left,
    required this.perDay,
    required this.pack,
    required this.countedOn,
    this.unit = '',
    this.reorderDays = 3,
    this.refills = 0,
  });

  /// Thousandths left on [countedOn], used per day, and added by one refill.
  final int left, perDay, pack;
  final DateTime countedOn;
  final String unit;

  /// Days before it finishes to buy the next one.
  final int reorderDays;

  /// Refills recorded so far.
  final int refills;

  /// Quantity left on [day], assuming the daily use was kept.
  int leftOn(DateTime day) {
    final elapsed = _days(countedOn, day);
    return elapsed <= 0 ? left : (left - perDay * elapsed).clamp(0, left);
  }

  /// Whole days of use left on [day].
  int daysLeftOn(DateTime day) => leftOn(day) ~/ perDay;

  /// The first day without enough left.
  DateTime get finishesOn =>
      DateTime(countedOn.year, countedOn.month, countedOn.day + left ~/ perDay);

  DateTime get reorderOn {
    final finishes = finishesOn;
    final reorder = DateTime(
      finishes.year,
      finishes.month,
      finishes.day - reorderDays,
    );
    final counted = DateTime(countedOn.year, countedOn.month, countedOn.day);
    return reorder.isBefore(counted) ? counted : reorder;
  }

  /// Days one refill lasts, at least one.
  int get packDays => (pack ~/ perDay).clamp(1, 3660);

  SupplyStock refilled(DateTime on) => SupplyStock(
    left: leftOn(on) + pack,
    perDay: perDay,
    pack: pack,
    countedOn: on.isBefore(countedOn)
        ? countedOn
        : DateTime(on.year, on.month, on.day),
    unit: unit,
    reorderDays: reorderDays,
    refills: refills + 1,
  );

  SupplyStock counted(int quantity, DateTime on) => SupplyStock(
    left: quantity,
    perDay: perDay,
    pack: pack,
    countedOn: DateTime(on.year, on.month, on.day),
    unit: unit,
    reorderDays: reorderDays,
    refills: refills,
  );

  Map<String, Object> toJson() => {
    'left': left,
    'use': perDay,
    'pack': pack,
    'on': countedOn.toIso8601String(),
    if (unit.isNotEmpty) 'unit': unit,
    'before': reorderDays,
    if (refills > 0) 'n': refills,
  };

  static SupplyStock? fromJson(Object? value) {
    if (value is! Map) return null;
    final left = value['left'], use = value['use'], pack = value['pack'];
    final on = DateTime.tryParse('${value['on']}');
    final before = value['before'], n = value['n'], unit = value['unit'];
    if (left is! int || use is! int || pack is! int || on == null) return null;
    if (left < 0 || use <= 0 || pack <= 0) return null;
    if (left > maxQuantity || use > maxQuantity || pack > maxQuantity) {
      return null;
    }
    return SupplyStock(
      left: left,
      perDay: use,
      pack: pack,
      countedOn: on,
      unit: unit is String ? unit : '',
      reorderDays: before is int && before >= 0 && before <= 90 ? before : 3,
      refills: n is int && n > 0 ? n : 0,
    );
  }

  static const maxQuantity = 100000000;
}

int _days(DateTime from, DateTime to) => DateTime.utc(
  to.year,
  to.month,
  to.day,
).difference(DateTime.utc(from.year, from.month, from.day)).inDays;

/// Reads a quantity such as "0.5" into thousandths, or null.
int? parseQuantity(String text) {
  final match = RegExp(r'^(\d{1,5})(?:\.(\d{1,3}))?$').firstMatch(text.trim());
  if (match == null) return null;
  return int.parse(match[1]!) * 1000 +
      int.parse((match[2] ?? '').padRight(3, '0'));
}

/// Writes thousandths without trailing zeros.
String quantityText(int thousandths) {
  final whole = thousandths ~/ 1000, part = thousandths % 1000;
  if (part == 0) return '$whole';
  return '$whole.${part.toString().padLeft(3, '0').replaceFirst(RegExp(r'0+$'), '')}';
}
