import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/categories.dart';
import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/money_message.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/statement_line.dart';
import 'package:finance_app/ui/common/ledger_icons.dart';
import 'package:flutter/material.dart';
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

  test('new real-life categories sit in their groups with icons', () {
    final expected = {
      'Electricity': CategoryGroup.home,
      'Travel home': CategoryGroup.travel,
      'Weddings & functions': CategoryGroup.people,
      'Loan interest': CategoryGroup.bills,
    };
    for (final MapEntry(key: name, value: group) in expected.entries) {
      expect(categoryInfo(name)?.group, group);
      expect(
        usualCategoryIcon(name),
        isNot(Icons.receipt_long_outlined),
        reason: '$name should have its own icon',
      );
    }
    expect(categoryMatches('Electricity', 'tneb'), isTrue);
    expect(categoryMatches('Weddings & functions', 'housewarming'), isTrue);
    expect(categoryMatches('Gifts', 'wedding gift'), isTrue);
    expect(categoryLike('wedding gift')?.name, 'Gifts');
    expect(categoryLike('wedding catering')?.name, 'Weddings & functions');
    expect(categoryMatches('Travel home', 'native'), isTrue);
    expect(categoryMatches('Loan interest', 'gold loan interest'), isTrue);
  });

  test('search words find DTH, school fees, purifier and whole-word RO', () {
    expect(categoryMatches('Mobile & internet', 'DTH'), isTrue);
    expect(categoryMatches('Education', 'school fees'), isTrue);
    expect(categoryMatches('Drinking water', 'purifier'), isTrue);
    expect(categoryMatches('Drinking water', 'RO'), isTrue);
    expect(categoryMatches('Drinking water', 'ro'), isTrue);
    expect(categoryMatches('Groceries', 'RO'), isFalse);
    expect(categoryMatches('Rohan', 'RO'), isFalse);
    expect(categoryMatches('Electronics', 'RO'), isFalse);
    expect(categoryMatches('Shared flat', 'RO'), isFalse);
    expect(categoryMatches('Rent', 'RO'), isFalse);
    expect(categoryMatches('Mobile & internet', 'RO'), isFalse);
    expect(
      categoryForTitle('Paid Rohan', TransactionKind.expense, const []),
      isNull,
    );
    expect(
      categoryForTitle('RO filter service', TransactionKind.expense, const []),
      'Drinking water',
    );
  });

  test('Swiggy and Zomato suggest Food delivery, Instamart wins for Groceries', () {
    expect(merchantCategory('Paid Rs 350 to Swiggy'), 'Food delivery');
    expect(merchantCategory('Paid Rs 280 to Zomato'), 'Food delivery');
    expect(merchantCategory('Paid Rs 420 to Swiggy Instamart'), 'Groceries');
    expect(merchantCategory('Paid Rs 420 to SWIGGY-INSTAMART'), 'Groceries');
    expect(merchantCategory('Paid Rs 420 to swiggyinstamart@icici'), 'Groceries');
    expect(merchantCategory('Paid Rs 1800 for electricity'), 'Electricity');
    expect(merchantCategory('Paid Rs 1800 to TNEB'), 'Electricity');
    expect(merchantCategory('Paid Rs 299 to Airtel'), 'Mobile & internet');
    expect(merchantCategory('Paid Rs 299 to Jio'), 'Mobile & internet');
    expect(merchantCategory('Paid Rs 999 broadband bill'), 'Mobile & internet');
  });

  test('new categories classify under the right spending need', () {
    expect(spendingNeed('Electricity'), SpendingNeed.must);
    expect(spendingNeed('Travel home'), SpendingNeed.need);
    expect(spendingNeed('Weddings & functions'), SpendingNeed.need);
    expect(spendingNeed('Loan interest'), SpendingNeed.must);
  });

  test('Utilities budget counts Electricity unless the same workspace has one', () {
    final month = DateTime(2026, 12, 1);
    LedgerTransaction expense(String id, String space, String category, int paise) =>
        LedgerTransaction(
          id: id,
          workspaceId: space,
          title: category,
          category: category,
          date: DateTime(2026, 12, 10),
          kind: TransactionKind.expense,
          postings: [Posting('bank', -paise), Posting('expense', paise)],
        );
    final tx = [
      expense('u-me', 'me', 'Utilities', 30000),
      expense('e-me', 'me', 'Electricity', 150000),
      expense('u-tg', 'together', 'Utilities', 40000),
      expense('e-tg', 'together', 'Electricity', 200000),
    ];
    const meUtilities = Budget(
      id: 'b-u-me',
      workspaceId: 'me',
      title: 'Utilities',
      category: 'Utilities',
      limitPaise: 300000,
    );
    const meElectricity = Budget(
      id: 'b-e-me',
      workspaceId: 'me',
      title: 'Electricity',
      category: 'Electricity',
      limitPaise: 200000,
    );
    const tgUtilities = Budget(
      id: 'b-u-tg',
      workspaceId: 'together',
      title: 'Utilities',
      category: 'Utilities',
      limitPaise: 400000,
    );
    expect(budgetSpent(meUtilities, tx, month, budgets: [meUtilities]), 180000);
    expect(
      budgetSpent(meUtilities, tx, month, budgets: [meUtilities, meElectricity]),
      30000,
    );
    expect(
      budgetSpent(meElectricity, tx, month, budgets: [meUtilities, meElectricity]),
      150000,
    );
    // A personal Electricity budget must not affect a Together Utilities budget.
    expect(
      budgetSpent(tgUtilities, tx, month, budgets: [tgUtilities, meElectricity]),
      240000,
    );
  });

  test('a hand-picked category beats a matching rule while imports get it', () {
    final app = decodeBook(null, 'A');
    addTearDown(app.dispose);
    app.saveItem(
      const PlannerItem(
        id: 'rule-cafe',
        workspace: 'me',
        type: PlanType.rule,
        title: 'cafe',
        note: 'Dining out',
      ),
    );
    final day = DateTime(2026, 12, 20);
    app.addTransaction(
      LedgerTransaction(
        id: 'manual-picked',
        workspaceId: 'me',
        title: 'Corner Cafe',
        category: 'Tea and snacks',
        date: day,
        kind: TransactionKind.expense,
        postings: const [Posting('bank', -10000), Posting('expense', 10000)],
      ),
      categoryChosen: true,
    );
    app.addTransaction(
      LedgerTransaction(
        id: 'manual-default',
        workspaceId: 'me',
        title: 'Office Cafe',
        category: 'Other',
        date: day,
        kind: TransactionKind.expense,
        postings: const [Posting('bank', -15000), Posting('expense', 15000)],
      ),
    );
    expect(
      app.addStatementLine(
        StatementLine('csv-cafe', day, 'Beach Cafe', -20000),
        app.accounts.first,
        'CSV',
      ),
      isTrue,
    );
    String categoryOf(String id) =>
        app.transactions.firstWhere((t) => t.id == id).category;
    expect(categoryOf('manual-picked'), 'Tea and snacks');
    expect(categoryOf('manual-default'), 'Dining out');
    expect(categoryOf('import-${app.accounts.first.id}-csv-cafe'), 'Dining out');
  });
}
