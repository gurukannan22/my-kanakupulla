/// Convert decimal grams to integer milligrams without rounding.
int? parseGoldWeight(String input, {bool allowZero = false}) {
  final value = input.trim();
  if (!RegExp(r'^\d{1,6}(\.\d{1,3})?$').hasMatch(value)) return null;
  final parts = value.split('.');
  final mg =
      int.parse(parts.first) * 1000 +
      (parts.length == 2 ? int.parse(parts.last.padRight(3, '0')) : 0);
  return mg > 0 || allowZero ? mg : null;
}

String goldWeight(int mg) {
  final grams = mg ~/ 1000;
  final fraction = (mg % 1000)
      .toString()
      .padLeft(3, '0')
      .replaceFirst(RegExp(r'0+$'), '');
  return fraction.isEmpty ? '$grams g' : '$grams.$fraction g';
}
