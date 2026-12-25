import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/investment_worth.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/statistics.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/record_presentation.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/account_detail/edit_account_screen.dart';
import 'package:finance_app/ui/screens/accounts/accounts_screen.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/screens/reports/reports_screen.dart';
import 'package:finance_app/ui/screens/transactions/records_header.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerAccount _account(
  String id, {
  int opening = 0,
  String icon = 'bank',
  AccountKind kind = AccountKind.asset,
}) => LedgerAccount(
  id: id,
  name: 'Sample $id',
  kind: kind,
  ownerId: 'me',
  icon: icon,
  openingPaise: opening,
);

AppController _book(LedgerAccount account) {
  final app = decodeBook(null, 'Fixture')..addAccount(account);
  addTearDown(app.dispose);
  return app;
}

DateTime _day(int offset) {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day + offset);
}

void _spend(AppController app, String account, int paise, DateTime date) =>
    app.addTransaction(
      LedgerTransaction(
        id: 'spend-${date.toIso8601String()}',
        workspaceId: 'me',
        title: 'Sample expense',
        date: date,
        kind: TransactionKind.expense,
        category: 'Food',
        postings: [Posting(account, -paise), Posting('expense', paise)],
      ),
    );

LedgerAccount _saved(AppController app, String id) =>
    app.ledger.accountsFor('me').firstWhere((a) => a.id == id);

int _on(AppController app, String id, DateTime day) =>
    accountBalanceOn(_saved(app, id), app.ledger.transactionsFor('me'), day);

PlannerItem _worth(AppController app, String title, int paise, DateTime date) {
  final item = PlannerItem(
    id: title,
    workspace: 'me',
    type: PlanType.investment,
    title: title,
    amount: paise,
    date: date,
    account: 'fund',
  );
  app.saveItem(item);
  return app.items.firstWhere((i) => i.id == title);
}

Future<void> _show(WidgetTester tester, AppController app, Widget page) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(theme: buildTheme(), home: page),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  const bank = AccountKind.asset, owes = AccountKind.liability;
  for (final (name, account, target) in [
    ('bank up', _account('a', opening: 50000), 90000),
    ('bank down', _account('a', opening: 50000), 20000),
    ('bank overdrawn', _account('a', opening: 50000), -15000),
    ('cash to zero', _account('a', opening: 50000, icon: 'cash'), 0),
    (
      'card owes more',
      _account('a', opening: -50000, icon: 'card', kind: owes),
      -80000,
    ),
    (
      'card in credit',
      _account('a', opening: -50000, icon: 'card', kind: owes),
      7000,
    ),
    (
      'loan owes less',
      _account('a', opening: -900000, icon: 'loan', kind: owes),
      -850000,
    ),
    (
      'deposit with interest',
      _account('a', opening: 100000, icon: 'fd', kind: bank),
      107050,
    ),
  ]) {
    for (final mode in BalanceAdjustmentMode.values) {
      test('$name, ${mode.name}: balance, net worth and reports', () {
        final app = _book(account);
        _spend(app, 'a', 1234, _day(0));
        final before = app.ledger.transactionsFor('me');
        final accounts = app.ledger.accountsFor('me');
        final worth = netWorth(accounts, before);
        final balance = _on(app, 'a', _day(0));
        final month = summarize(before, _day(0));

        expect(
          app.reconcileAccountBalance(
            _saved(app, 'a'),
            expectedBalance: balance,
            targetPaise: target,
            mode: mode,
          ),
          isTrue,
        );

        final back = decodeBook(encodeBook(app), 'Restored');
        addTearDown(back.dispose);
        for (final book in [app, back]) {
          final after = book.ledger.transactionsFor('me');
          final own = book.ledger.accountsFor('me');
          final sheet = balanceSheet(own, after);
          expect(accountBalance(_saved(book, 'a'), after), target);
          expect(netWorth(own, after), worth + target - balance);
          expect(sheet.ownedTotal - sheet.owedTotal, netWorth(own, after));
          expect(
            netWorthSeries(own, after, _day(0)).last.worth,
            netWorth(own, after),
          );
          final now = summarize(after, _day(0));
          expect(now.incomePaise, month.incomePaise);
          expect(now.expensePaise, month.expensePaise);
          expect(monthlySeries(after, _day(0)).last.expense, 1234);
          expect(cashEntries(after), hasLength(1));
          expect(recordTotals(after), (spent: 1234, received: 0));
          final added = after.where((t) => t.balanceAdjustmentPaise != null);
          if (mode == BalanceAdjustmentMode.opening) {
            expect(added, isEmpty);
          } else {
            expect(added.single.balanceAdjustmentPaise, target - balance);
            expect(ledgerCsv(added), contains('adjustment'));
          }
        }
      });
    }
    test('$name, check: observation leaves balances and reports intact', () {
      final app = _book(account);
      _spend(app, 'a', 1234, _day(0));
      final records = app.transactions;
      final balance = _on(app, 'a', _day(0));
      final worth = netWorth(app.accounts, records);
      final monthly = summarize(records, _day(0));
      final eligible = account.kind == bank && account.icon != 'fd';

      expect(
        app.saveBalanceCheck(
          _saved(app, 'a'),
          expectedBalance: balance,
          targetPaise: target,
        ),
        eligible,
      );
      expect(app.openBalanceGap?.id, eligible ? 'a' : null);
      expect(app.transactions, orderedEquals(records));
      expect(_on(app, 'a', _day(0)), balance);
      expect(netWorth(app.accounts, app.transactions), worth);
      final after = summarize(app.transactions, _day(0));
      expect(after.incomePaise, monthly.incomePaise);
      expect(after.expensePaise, monthly.expensePaise);
    });
  }

  test('a balance check must use the same fresh preview as an adjustment', () {
    final app = _book(_account('a', opening: 100000));
    final account = _saved(app, 'a');
    _spend(app, 'a', 10000, _day(0));
    expect(
      () => app.saveBalanceCheck(
        account,
        expectedBalance: 100000,
        targetPaise: 80000,
      ),
      throwsStateError,
    );
    expect(app.openBalanceGap, isNull);
    expect(
      app.saveBalanceCheck(account, expectedBalance: 90000, targetPaise: 80000),
      isTrue,
    );
    expect(app.openBalanceGap?.id, account.id);
    expect(_on(app, 'a', _day(0)), 90000);
    expect(app.transactions.single.balanceAdjustmentPaise, isNull);
  });

  test('future-dated records stay out of an adjustment made today', () {
    final app = _book(_account('a', opening: 100000));
    _spend(app, 'a', 20000, _day(3));
    app.reconcileAccountBalance(
      _saved(app, 'a'),
      expectedBalance: 100000,
      targetPaise: 95000,
      mode: BalanceAdjustmentMode.record,
    );
    expect(_on(app, 'a', _day(0)), 95000);
    expect(_on(app, 'a', _day(3)), 75000);
  });

  group('valuations', () {
    AppController fund() =>
        _book(_account('fund', opening: 100000, icon: 'invest'));

    PlannerItem value(String suffix, int amount, int offset) => PlannerItem(
      id: 'valuation-$suffix',
      workspace: 'me',
      type: PlanType.investment,
      title: 'Fund value',
      account: 'fund',
      date: _day(offset),
      amount: amount,
    );

    test('a backdated value leaves a later contribution as money put in', () {
      final app = _book(_account('fund', opening: 5000000, icon: 'invest'))
        ..addAccount(_account('bank', opening: 300000));
      app.addTransaction(
        LedgerTransaction(
          id: 'deposit',
          workspaceId: 'me',
          title: 'Contribution',
          date: _day(-1),
          kind: TransactionKind.transfer,
          postings: const [Posting('bank', -300000), Posting('fund', 300000)],
        ),
      );
      final before = app.durableRevision;
      expect(
        app.saveInvestmentValuation(
          value('first', 5200000, -2),
          updateBalance: true,
        ),
        isTrue,
      );
      expect(app.durableRevision, before + 1);
      expect(_on(app, 'fund', _day(-2)), 5200000);
      expect(_on(app, 'fund', _day(0)), 5500000);
      final holding = investmentWorths(
        accounts: [_saved(app, 'fund')],
        transactions: app.transactions,
        items: app.items,
        days: [_day(0)],
        today: _day(0),
      ).single;
      expect((holding.invested, holding.growth), (5300000, 200000));
      expect(
        app.saveInvestmentValuation(
          value('future', 9000000, 1),
          updateBalance: false,
        ),
        isFalse,
      );
    });

    test('an applied value with no adjustment still anchors a later day', () {
      final app = fund();
      expect(
        app.saveInvestmentValuation(
          value('later', 100000, -1),
          updateBalance: false,
        ),
        isTrue,
      );
      expect(app.transactions, isEmpty);
      expect(app.items.single.done, isFalse);
      expect(app.applyValuation(app.items.single), isTrue);
      expect(app.transactions, isEmpty);
      expect(
        app.saveInvestmentValuation(
          value('earlier', 90000, -2),
          updateBalance: true,
        ),
        isTrue,
      );
      expect(_on(app, 'fund', _day(-2)), 90000);
      expect(_on(app, 'fund', _day(-1)), 100000);
    });

    test(
      'an earlier saved value stays in history after a newer one is applied',
      () {
        final app = fund();
        final old = value('draft', 90000, -2);
        expect(app.saveInvestmentValuation(old, updateBalance: false), isTrue);
        expect(
          app.saveInvestmentValuation(
            value('current', 120000, -1),
            updateBalance: true,
          ),
          isTrue,
        );
        expect(app.items, contains(old));
        expect(app.canApplySavedValuation(old), isFalse);
        expect(app.applyValuation(old), isFalse);
        expect(_on(app, 'fund', _day(-2)), 100000);
        expect(_on(app, 'fund', _day(-1)), 120000);
      },
    );

    test('undo restores an applied posting and its status in one change', () {
      final app = fund();
      expect(
        app.saveInvestmentValuation(
          value('later', 120000, -1),
          updateBalance: true,
        ),
        isTrue,
      );
      expect(
        app.saveInvestmentValuation(
          value('earlier', 90000, -2),
          updateBalance: true,
        ),
        isTrue,
      );
      final posting = app.transactions.firstWhere(
        (t) => t.id == 'value-valuation-earlier',
      );
      final deleteRevision = app.durableRevision;
      final undo = app.deleteRecord(posting);
      expect(undo, isNotNull);
      expect(app.durableRevision, deleteRevision + 1);
      expect(_on(app, 'fund', _day(-2)), 100000);
      expect(_on(app, 'fund', _day(-1)), 120000);
      expect(
        app.items.firstWhere((i) => i.id == 'valuation-earlier').done,
        isFalse,
      );

      undo!();
      expect(app.durableRevision, deleteRevision + 2);
      expect(app.transactions, contains(posting));
      expect(
        app.items.firstWhere((i) => i.id == 'valuation-earlier').done,
        isTrue,
      );
      expect(_on(app, 'fund', _day(-2)), 90000);
      expect(_on(app, 'fund', _day(-1)), 120000);
    });

    test('an earlier one keeps what a later one says', () {
      final app = fund();
      expect(app.applyValuation(_worth(app, 'New', 120000, _day(-1))), isTrue);
      expect(app.applyValuation(_worth(app, 'Old', 90000, _day(-40))), isTrue);
      expect(_on(app, 'fund', _day(-41)), 100000);
      expect(_on(app, 'fund', _day(-40)), 90000);
      expect(_on(app, 'fund', _day(-2)), 90000);
      expect(_on(app, 'fund', _day(-1)), 120000);
      expect(app.applyValuation(app.items.first), isFalse);
      final month = summarize(app.ledger.transactionsFor('me'), _day(-1));
      expect((month.incomePaise, month.expensePaise), (0, 0));

      final old = app.ledger
          .transactionsFor('me')
          .firstWhere((t) => t.title == 'Old');
      expect(app.deleteRecord(old), isNull);
      expect(_on(app, 'fund', _day(-2)), 100000);
      expect(_on(app, 'fund', _day(-1)), 120000);
    });

    test('a later one that changes nothing any more goes away', () {
      final app = fund();
      app.applyValuation(_worth(app, 'New', 120000, _day(-1)));
      app.applyValuation(_worth(app, 'Old', 120000, _day(-40)));
      expect(app.ledger.transactionsFor('me').single.title, 'Old');
      expect(_on(app, 'fund', _day(0)), 120000);
    });

    test('a value for a later date is not applied yet', () {
      final app = fund();
      expect(app.applyValuation(_worth(app, 'Soon', 1, _day(2))), isFalse);
      expect(app.ledger.transactionsFor('me'), isEmpty);
    });

    test('a loss reads as a loss, not as a transfer', () {
      final app = fund();
      app.applyValuation(_worth(app, 'Dip', 80000, _day(-1)));
      final t = app.ledger.transactionsFor('me').single;
      expect(recordHeading(t), 'Valuation change');
      expect(recordTypeLabel(t), 'Adjustment');
      expect(signedAmount(t), '−₹200.00');
      expect(recordRoute(t, {'fund': 'Fund'}), 'Fund');
    });
  });

  for (final (name, account) in [
    ('an overdrawn bank account', _account('a', opening: -50000)),
    (
      'a card in credit',
      _account('a', opening: 50000, icon: 'card', kind: owes),
    ),
    ('a bank account', _account('a', opening: 50000)),
    ('a card', _account('a', opening: -50000, icon: 'card', kind: owes)),
  ]) {
    testWidgets('renaming $name keeps its opening balance', (tester) async {
      final app = _book(account);
      await _show(tester, app, EditAccountScreen(account: account));
      await tester.enterText(
        find.widgetWithText(TextFormField, account.name).first,
        'Renamed',
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Save'));
      expect(_saved(app, 'a').name, 'Renamed');
      expect(_saved(app, 'a').openingPaise, account.openingPaise);
    });
  }

  test('records up to today are worked out again after a change', () {
    final app = _book(_account('a', opening: 100000));
    List<LedgerTransaction> all() => app.ledger.transactionsFor('me');
    expect(recordsToday(all()), same(all()));
    _spend(app, 'a', 20000, _day(1));
    _spend(app, 'a', 5000, DateTime.now());
    expect(all(), hasLength(2));
    expect(recordsToday(all()).single.amountPaise, 5000);
    expect(accountBalance(_saved(app, 'a'), recordsToday(all())), 95000);
  });

  for (final (name, page) in [
    ('Home', HomeScreen(onTab: (_) {}, onAdd: () {})),
    ('Accounts', const AccountsScreen()),
    (
      'an account page',
      const AccountDetailScreen(accountId: 'a', workspaceId: 'me'),
    ),
  ]) {
    testWidgets('$name leaves out records dated after today', (tester) async {
      final app = _book(_account('a', opening: 777700));
      if (!app.showBalance) app.toggleBalance();
      _spend(app, 'a', 222200, _day(3));
      await _show(tester, app, page);
      expect(find.textContaining('7,777'), findsWidgets);
      expect(find.text('₹5,555'), findsNothing);
    });
  }

  testWidgets('Statistics leaves out records dated after today', (
    tester,
  ) async {
    final app = _book(_account('a', opening: 777700));
    if (!app.showBalance) app.toggleBalance();
    _spend(app, 'a', 222200, _day(3));
    for (final tab in [StatTab.balance, StatTab.assets]) {
      await _show(tester, app, ReportsScreen(key: ValueKey(tab), tab: tab));
      expect(find.textContaining('7,777'), findsWidgets);
      expect(find.textContaining('5,555'), findsNothing);
    }
  });

  testWidgets('a new amount on an empty card is owed, as of today', (
    tester,
  ) async {
    final app = _book(_account('a', icon: 'card', kind: owes));
    _spend(app, 'a', 30000, _day(2));
    await _show(
      tester,
      app,
      const AccountDetailScreen(accountId: 'a', workspaceId: 'me'),
    );
    await _tap(tester, find.byTooltip('Adjust balance'));
    await _tap(tester, find.text('Record balance adjustment'));
    expect(find.text('Current balance: ₹0.00'), findsOneWidget);
    expect(find.text('Owed (−)'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField), '500');
    await tester.pumpAndSettle();
    expect(find.text('Entry today: −₹500.00'), findsOneWidget);
    await _tap(tester, find.text('Record adjustment'));
    expect(_on(app, 'a', _day(0)), -50000);
    expect(_on(app, 'a', _day(2)), -80000);
  });
}
