import 'ledger.dart';

final _number = RegExp(r'^\d+(\.\d{0,2})?$');

/// Whether every word of [query] is in the record's note, payee, category or labels,
/// or is its amount: "450", "₹1,250" and "lunch 450" all work.
bool recordMatches(LedgerTransaction t, String query) {
  final words = query
      .toLowerCase()
      .replaceAll('₹', ' ')
      .split(RegExp(r'\s+'))
      .where((w) => w.isNotEmpty);
  if (words.isEmpty) return true;
  final text = [
    t.title,
    t.payeeName,
    t.category,
    ...t.labels,
  ].join('\n').toLowerCase();
  final amount = t.amountPaise.abs();
  return words.every((w) => text.contains(w) || _isAmount(w, amount));
}

/// "450" is any amount of 450 rupees, with or without paise.
bool _isAmount(String word, int paise) {
  final digits = word.replaceAll(',', '');
  if (!_number.hasMatch(digits)) return false;
  final parts = digits.split('.');
  return int.tryParse(parts.first) == paise ~/ 100 &&
      (parts.length == 1 ||
          (paise % 100).toString().padLeft(2, '0').startsWith(parts.last));
}
