import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/quick_fill.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime(2026, 12, 23, 12);

LedgerTransaction _spent(
  String title,
  int daysAgo, {
  int paise = 2000,
  String account = 'bank',
  String category = 'Tea & snacks',
  List<String> labels = const [],
  String? refundOf,
}) => LedgerTransaction(
  id: '$title-$daysAgo',
  workspaceId: 'me',
  title: title,
  category: category,
  date: _now.subtract(Duration(days: daysAgo)),
  kind: TransactionKind.expense,
  labels: labels,
  refundOf: refundOf,
  postings: [Posting(account, -paise), Posting('expense', paise)],
);

void main() {
  group('usualExpenses', () {
    test('offers an expense added three times, filled in like the last', () {
      final usual = usualExpenses([
        _spent('Tea', 1, paise: 2500),
        _spent('tea ', 5),
        _spent('Tea', 9),
        _spent('Movie', 2),
      ], now: _now);
      expect(usual, hasLength(1));
      expect(usual.single.title, 'Tea');
      expect(usual.single.amountPaise, 2500);
      expect(usual.single.accountId, 'bank');
      expect(usual.single.times, 3);
    });

    test('leaves out old records, closed accounts and saved templates', () {
      final tea = [
        for (final d in [1, 2, 3]) _spent('Tea', d),
      ];
      expect(usualExpenses(tea, now: _now, accounts: {'cash'}), isEmpty);
      expect(usualExpenses(tea, now: _now, skipTitles: {'TEA'}), isEmpty);
      expect(
        usualExpenses([
          for (final d in [1, 2, 90]) _spent('Tea', d),
        ], now: _now),
        isEmpty,
      );
      expect(usualExpenses(tea, now: _now, limit: 0), isEmpty);
    });
  });

  group('labelSuggestions', () {
    final history = [
      _spent('Dinner', 1, category: 'Eating out', labels: ['Date night']),
      _spent('Tea', 2, labels: ['Office']),
      _spent('Tea', 3, labels: ['office', 'Room']),
    ];

    test('puts labels used with the category first, then the most used', () {
      expect(labelSuggestions(history, category: 'Eating out'), [
        'Date night',
        'Office',
        'Room',
      ]);
      expect(labelSuggestions(history).first, 'Office');
    });

    test('skips chosen labels and keeps to the limit', () {
      expect(labelSuggestions(history, chosen: ['OFFICE'], limit: 1), [
        'Date night',
      ]);
    });
  });
}
