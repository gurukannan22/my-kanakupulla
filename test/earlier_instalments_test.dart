import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/earlier_instalments.dart';
import 'package:finance_app/domain/investment_funding.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/term_deposit.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/full_date.dart';
import 'package:finance_app/ui/common/paid_instalments_field.dart';
import 'package:finance_app/ui/screens/account_detail/edit_account_screen.dart';
import 'package:finance_app/ui/screens/account_detail/rd_progress_card.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

LedgerAccount _rd({int opening = 0}) => LedgerAccount(
  id: 'rd',
  name: 'Bank RD',
  kind: AccountKind.asset,
  ownerId: 'me',
  icon: 'rd',
  openingPaise: opening,
);

const _bank = LedgerAccount(
  id: 'bank',
  name: 'Savings',
  kind: AccountKind.asset,
  ownerId: 'me',
);

/// Three instalments have fallen due since this date, whatever today is.
DateTime get _first {
  final today = DateUtils.dateOnly(DateTime.now());
  return nextMonth(DateTime(today.year, today.month, 1), -2, 1);
}

AppController _book() {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  app.addAccount(_bank);
  return app;
}

/// The RD as it was saved before paid instalments were asked for.
AppController _bookWithPendingRd({int opening = 600000}) => _book()
  ..addAccount(
    _rd(opening: opening),
    depositTerms: const DepositTerms(annualRateBasisPoints: 700),
    funding: InvestmentFunding(
      sourceId: 'bank',
      amountPaise: 200000,
      dueDate: _first,
    ),
  );

LedgerAccount _saved(AppController app) =>
    app.accounts.singleWhere((a) => a.id == 'rd');

void main() {
  test('counts due dates on the same day of each month', () {
    final first = DateTime(2026, 10, 12);
    expect(dueDatesThrough(first, DateTime(2026, 12, 23)), 3);
    expect(dueDatesThrough(first, DateTime(2026, 12, 11)), 2);
    expect(dueDatesThrough(first, DateTime(2026, 10, 11)), 0);
    expect(dueDateAfter(DateTime(2026, 8, 31), 6), DateTime(2027, 2, 28));
    int likely(int? balance) => likelyPaidInstalments(
      first: first,
      amountPaise: 200000,
      balancePaise: balance,
      today: DateTime(2026, 12, 12),
    );
    expect(likely(null), 2, reason: 'the one due today may still be unpaid');
    expect(likely(600000), 3);
    expect(likely(450000), 2);
    expect(likely(0), 0);
  });

  test('an RD that already started keeps its paid instalments', () {
    final app = _book();
    final added = app.addAccount(
      _rd(opening: 603500),
      depositTerms: const DepositTerms(annualRateBasisPoints: 700),
      funding: InvestmentFunding(
        sourceId: 'bank',
        amountPaise: 200000,
        dueDate: _first,
        paidCount: 3,
      ),
    );
    expect(added, isTrue);
    expect(app.transactions, isEmpty);
    expect(app.items.single.date, nextMonth(_first, 3, 1));
    expect(app.items.single.date!.isAfter(DateTime.now()), isTrue);

    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    final progress = restored.recurringDepositProgress(
      _saved(restored),
      DateTime.now(),
    );
    expect(progress.earlier!.count, 3);
    expect(progress.earlier!.dates.first, _first);
    expect(progress.principalPaise, 600000);
    expect(progress.interestPaise, greaterThanOrEqualTo(3500));
  });

  test('more instalments than have fallen due are refused', () {
    final app = _book();
    expect(
      app.addAccount(
        _rd(),
        funding: InvestmentFunding(
          sourceId: 'bank',
          amountPaise: 200000,
          dueDate: _first,
          paidCount: 4,
        ),
      ),
      isFalse,
    );
    expect(app.items, isEmpty);
  });

  test('deleting the RD forgets its paid instalments', () {
    final app = _bookWithPendingRd();
    final rd = _saved(app);
    app.setEarlierInstalments(
      rd,
      EarlierInstalments(first: _first, amountPaise: 200000, count: 3),
    );
    expect(
      app.deleteAccount(
        rd,
        confirmedFundingPlans: app.pendingFundingPlansForDeletion(rd),
      ),
      isTrue,
    );
    expect(encodeBook(app).toString(), isNot(contains('earlierInstalments')));
  });

  Future<void> show(WidgetTester tester, AppController app, Widget child) {
    tester.view
      ..physicalSize = const Size(480, 1600)
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    return tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: child),
      ),
    );
  }

  testWidgets('one tap repairs an RD saved with past instalments as due', (
    tester,
  ) async {
    final app = _bookWithPendingRd();
    expect(app.items.single.date, _first);
    await show(
      tester,
      app,
      Scaffold(
        body: SingleChildScrollView(child: _LiveCard(app: app)),
      ),
    );
    expect(find.text('0 recorded'), findsOneWidget);
    await tester.tap(find.text('Yes, mark paid'));
    await tester.pumpAndSettle();
    expect(app.items.single.date, nextMonth(_first, 3, 1));
    expect(app.transactions, isEmpty);
    expect(find.text('Yes, mark paid'), findsNothing);
    await tester.tap(find.text('Instalment timeline'));
    await tester.pumpAndSettle();
    expect(find.text('In the opening balance'), findsNWidgets(3));
    expect(find.text(fullDate(_first)), findsOneWidget);
  });

  testWidgets('declining leaves the plan as it was and stops asking', (
    tester,
  ) async {
    final app = _bookWithPendingRd();
    await show(tester, app, Scaffold(body: _LiveCard(app: app)));
    await tester.tap(find.text('Not paid'));
    await tester.pumpAndSettle();
    expect(app.items.single.date, _first);
    expect(find.text('Not paid'), findsNothing);
  });

  testWidgets('the start and paid instalments of an RD can be edited', (
    tester,
  ) async {
    final app = _bookWithPendingRd(opening: 0);
    await show(tester, app, EditAccountScreen(account: _saved(app)));
    await tester.pumpAndSettle();
    expect(find.text('First instalment'), findsOneWidget);
    expect(find.byType(PaidInstalmentsField), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.tap(find.byKey(const ValueKey('paid-instalments-more')));
      await tester.pump();
    }
    expect(find.text('3 of 3 due so far'), findsOneWidget);
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(_saved(app).openingPaise, 600000);
    expect(app.items.single.date, nextMonth(_first, 3, 1));
  });
}

/// The card reading the live book, as the account screen shows it.
class _LiveCard extends StatelessWidget {
  const _LiveCard({required this.app});
  final AppController app;

  @override
  Widget build(BuildContext context) => RdProgressCard(account: _saved(app));
}
