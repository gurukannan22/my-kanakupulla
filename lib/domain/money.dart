final _amountPattern = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$');

/// Parses "1,250.5" into paise. When allowed, zero is returned as 0.
int? parseRupees(String input, {bool allowZero = false}) {
  if (input.contains(',') &&
      !RegExp(
        r'^(?:\d{1,3}(?:,\d{3})+|\d{1,2}(?:,\d{2})*,\d{3})(?:\.\d{1,2})?$',
      ).hasMatch(input.trim())) {
    return null;
  }
  final m = _amountPattern.firstMatch(input.replaceAll(',', '').trim());
  if (m == null) return null;
  final paise =
      int.parse(m.group(1)!) * 100 +
      int.parse((m.group(2) ?? '0').padRight(2, '0'));
  return paise > 0 || allowZero ? paise : null;
}
