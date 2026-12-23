import 'package:finance_app/domain/categories.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction _spent(String title, String category, int day) =>
    LedgerTransaction(
      id: '$title-$day',
      workspaceId: 'me',
      title: title,
      category: category,
      date: DateTime(2026, 12, day),
      kind: TransactionKind.expense,
      postings: const [Posting('bank', -100), Posting('expense', 100)],
    );

void main() {
  test('names are unique and income stays apart from spending', () {
    final names = categoryCatalogue.map((c) => c.name.toLowerCase()).toList();
    expect(names.toSet().length, names.length);
    expect(
      categoriesFor(TransactionKind.income).map((c) => c.name),
      isNot(contains('Groceries')),
    );
    expect(
      categoriesFor(TransactionKind.expense).map((c) => c.name),
      isNot(contains('Salary')),
    );
  });

  test('everyday words find a category', () {
    expect(categoryMatches('Partner', 'girlfriend'), isTrue);
    expect(categoryMatches('Shared flat', 'roommate'), isTrue);
    expect(categoryMatches('Groceries', 'girlfriend'), isFalse);
  });

  test('a note suggests a category, and past choices win', () {
    String? suggest(String title, [List<LedgerTransaction> past = const []]) =>
        categoryForTitle(title, TransactionKind.expense, past);
    expect(suggest('Petrol'), 'Fuel');
    expect(suggest(''), isNull);
    expect(suggest('qwxyz'), isNull);
    expect(
      suggest('Petrol', [_spent('Petrol', 'Office car', 2)]),
      'Office car',
    );
  });

  test('used categories come most used first', () {
    final used = usedCategories(
      [_spent('a', 'Rent', 1), _spent('b', 'Fuel', 2), _spent('c', 'Fuel', 3)],
      TransactionKind.expense,
      now: DateTime(2026, 12, 20),
    );
    expect(used.first, 'Fuel');
    expect(used, contains('Rent'));
  });

  test('an own category borrows the look of the closest one', () {
    expect(categoryLike('Petrol')?.name, 'Fuel');
    expect(categoryLike('Food')?.name, 'Dining out');
    expect(categoryLike('fuel')?.name, 'Fuel');
    expect(categoryLike('qwxyz'), isNull);
    expect(categoryLike(' '), isNull);
  });
}
