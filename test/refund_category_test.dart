import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction expense(
  String id,
  String category,
  int amount, {
  String workspace = 'me',
  String? refundOf,
  int month = 11,
}) => LedgerTransaction(
  id: id,
  workspaceId: workspace,
  title: id,
  category: category,
  date: DateTime(2026, month, 10),
  kind: TransactionKind.expense,
  refundOf: refundOf,
  postings: [Posting('cash', -amount), Posting('expense', amount)],
);

int spent(
  String category,
  Iterable<LedgerTransaction> entries, {
  int month = 11,
}) => budgetSpent(
  Budget(
    id: category,
    workspaceId: 'me',
    title: category,
    limitPaise: 100000,
    category: category,
  ),
  entries,
  DateTime(2026, month),
);

void main() {
  test('a refund offsets the purchase’s current category, not its old one', () {
    final entries = [
      expense('purchase', 'Groceries', 60000),
      expense('refund', 'Shopping', -30000, refundOf: 'purchase'),
      expense('another', 'Shopping', 20000),
      expense('purchase', 'Travel', 60000, workspace: 'together'),
    ];
    expect(spent('groceries', entries), 30000);
    expect(spent('Shopping', entries), 20000);
    expect(spent('Travel', entries), 0);
  });

  test(
    'a later refund retains its date and uses the older purchase category',
    () {
      final entries = [
        expense('purchase', 'Groceries', 60000, month: 10),
        expense('refund', 'Shopping', -30000, refundOf: 'purchase'),
        expense('another', 'Groceries', 45000),
      ];
      expect(spent('Groceries', entries, month: 10), 60000);
      expect(spent('Groceries', entries), 15000);
    },
  );

  test('a refund without an available original keeps its stored category', () {
    final entries = [
      expense('refund', 'Shopping', -15000, refundOf: 'missing'),
      expense('another', 'Shopping', 40000),
      expense('missing', 'Travel', 60000, workspace: 'together'),
    ];
    expect(spent('Shopping', entries), 25000);
  });
}
