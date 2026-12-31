import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';

/// A book with one income and one grocery expense today.
AppController statisticsBook() {
  final app = decodeBook(null, 'Fixture');
  void add(String title, String category, TransactionKind kind, int paise) =>
      app.addTransaction(
        LedgerTransaction(
          id: title,
          workspaceId: app.workspace,
          title: title,
          category: category,
          date: DateTime.now(),
          kind: kind,
          postings: kind == TransactionKind.income
              ? [Posting('bank', paise), Posting('income', -paise)]
              : [Posting('bank', -paise), Posting('expense', paise)],
        ),
      );
  add('Salary', 'Salary', TransactionKind.income, 5000000);
  add('Weekly shop', 'Groceries', TransactionKind.expense, 125000);
  return app;
}

/// Half a year of pay, rent, food, a card, a loan and a deposit.
AppController fullStatisticsBook() {
  final app = decodeBook(null, 'Fixture');
  final now = DateTime.now();
  DateTime day(int back) => DateTime(now.year, now.month, now.day - back, 9);
  void account(
    String id,
    String name,
    String icon, {
    AccountKind kind = AccountKind.asset,
    int opening = 0,
    int? limit,
  }) => app.addAccount(
    LedgerAccount(
      id: id,
      name: name,
      kind: kind,
      ownerId: 'me',
      icon: icon,
      openingPaise: opening,
      cardDetails: limit == null ? null : CardDetails(limitPaise: limit),
    ),
  );
  account('savings', 'Salary account', 'bank', opening: 8000000);
  account('rd', 'Recurring deposit', 'invest', opening: 3000000);
  account(
    'visa',
    'Shopping card',
    'card',
    kind: AccountKind.liability,
    limit: 10000000,
  );
  account(
    'bike',
    'Bike loan',
    'loan',
    kind: AccountKind.liability,
    opening: -6000000,
  );
  var n = 0;
  void add(
    String title,
    String category,
    int back,
    int paise, {
    String from = 'savings',
    List<String> labels = const [],
  }) => app.addTransaction(
    LedgerTransaction(
      id: 'r${n++}',
      workspaceId: 'me',
      title: title,
      payee: title,
      category: category,
      labels: labels,
      date: day(back),
      kind: category == 'Salary'
          ? TransactionKind.income
          : TransactionKind.expense,
      postings: category == 'Salary'
          ? [Posting(from, paise), Posting('income', -paise)]
          : [Posting(from, -paise), Posting('expense', paise)],
    ),
  );
  for (var m = 0; m < 14; m++) {
    final back = m * 30;
    add('Salary', 'Salary', back + 6, 6000000);
    add('House rent', 'Rent', back + 5, 1500000);
    add(
      'Weekend trip',
      'Travel',
      back + 12,
      200000 + m * 40000,
      labels: ['Trip'],
    );
    add('Headphones', 'Shopping', back + 18, 350000, from: 'visa');
    for (var i = 0; i < 6; i++) {
      add('Vegetables', 'Groceries', back + 2 + i * 4, 60000 + i * 9000);
      add('Lunch', 'Dining out', back + 3 + i * 4, 30000 + i * 5000);
    }
  }
  void plan(
    String id,
    String title,
    int ahead,
    int paise,
    String note, {
    String to = '',
    String from = 'savings',
  }) => app.saveItem(
    PlannerItem(
      id: id,
      workspace: 'me',
      type: PlanType.bill,
      title: title,
      amount: paise,
      date: day(-ahead),
      note: note,
      account: from,
      destinationAccount: to,
      interval: 1,
    ),
  );
  plan('rent', 'House rent', 24, 1500000, 'Rent');
  plan('emi', 'Bike EMI', 9, 420000, '', to: 'bike');
  plan('rd-plan', 'RD instalment', 14, 500000, '', to: 'rd');
  plan('ott', 'Movies plan', 3, 64900, 'Entertainment', from: 'visa');
  plan('power', 'Electricity', -2, 180000, 'Electricity');

  // A fund that gained, gold that lost, and a valuation nobody used yet.
  account('fund', 'Index fund', 'invest', opening: 4000000);
  account('gold', 'Digital gold', 'digital-gold', opening: 1500000);
  account('fd', 'Fixed deposit', 'fd', opening: 5000000);
  void valued(String id, String on, int back, int paise, {bool use = true}) {
    final item = PlannerItem(
      id: id,
      workspace: 'me',
      type: PlanType.investment,
      title: id,
      amount: paise,
      date: day(back),
      account: on,
    );
    app.saveItem(item);
    if (use) app.applyValuation(app.items.firstWhere((i) => i.id == id));
  }

  valued('fund-1', 'fund', 70, 4300000);
  valued('fund-2', 'fund', 8, 4650000);
  valued('gold-1', 'gold', 45, 1420000);
  valued('rd-1', 'rd', 3, 3100000, use: false);
  return app;
}
