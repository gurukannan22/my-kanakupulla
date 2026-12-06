import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/app_scope.dart';
import 'package:finance_app/ui/screens/accounts/accounts_screen.dart';
import 'package:finance_app/ui/screens/goals/goals_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

const deposit = LedgerAccount(
  id: 'rd',
  name: 'Laptop RD',
  kind: AccountKind.asset,
  ownerId: 'me',
);
const goal = Goal(
  id: 'laptop',
  workspaceId: 'me',
  title: 'New laptop',
  savedPaise: 0,
  targetPaise: 6000000,
  detail: '',
);
final due = DateTime(2025, 2, 1);
final maturity = DateTime(2025, 3, 1);
final monthly = PlannerItem(
  id: 'monthly-laptop',
  workspace: 'me',
  type: PlanType.bill,
  title: 'Laptop contribution',
  amount: 3000000,
  date: due,
  account: 'cash',
  destinationAccount: 'rd',
  interval: 1,
);

AppController book() {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  app.addAccount(deposit, maturity: maturity);
  app.addGoal(goal);
  app.saveItem(monthly, goalId: goal.id);
  return app;
}

LedgerTransaction entry(
  String id,
  TransactionKind kind,
  int amount,
  String account,
  String offset, {
  DateTime? date,
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: id,
  date: date ?? due,
  kind: kind,
  status: RecordStatus.verified,
  postings: [Posting(account, amount), Posting(offset, -amount)],
);

void main() {
  setUp(() => kUseGoogleFonts = false);

  test('confirmed transfers reach a goal once and end the RD schedule', () {
    final app = book();
    app.recordDueBills(maturity);
    expect(app.transactions, isEmpty);
    expect(app.goals.single.savedPaise, 0);

    expect(app.recordPlan(monthly), isTrue);
    expect(app.recordPlan(monthly), isFalse);
    expect(app.goals.single.savedPaise, 3000000);
    expect(app.goals.single.active, isTrue);
    final last = app.items.single;
    expect(last.date, maturity);
    expect(app.recordPlan(last), isTrue);
    expect(app.items.single.done, isTrue);
    expect(app.goals.single.savedPaise, 6000000);
    expect(app.goals.single.reachedDate, maturity);
    expect(app.goalContributions(goal), hasLength(2));
    expect(summarize(app.transactions, due).expensePaise, 0);

    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    expect(restored.goals.single.reachedDate, maturity);
    expect(restored.goalForPlan(restored.items.single), goal.id);
    expect(restored.isMatured(deposit, on: due), isFalse);
    expect(restored.isMatured(deposit, on: maturity), isTrue);
    final removed = restored.goalContributions(goal).first.transfer;
    restored.revise(removed, null);
    expect(restored.goals.single.active, isTrue);
    expect(restored.goals.single.savedPaise, 3000000);
    expect(restored.goalContributions(goal), hasLength(1));
  });

  test('combines both statement sides and keeps their import identities', () {
    final app = book();
    final debit = entry(
      'import-cash-debit',
      TransactionKind.expense,
      -3000000,
      'cash',
      'expense',
    );
    final credit = entry(
      'import-rd-credit',
      TransactionKind.income,
      3000000,
      'rd',
      'income',
    );
    app.addTransaction(debit);
    app.addTransaction(credit);
    expect(
      app.plannedTransferMatches(monthly),
      unorderedEquals([debit, credit]),
    );
    expect(app.recordPlan(monthly), isFalse);
    expect(app.plannedTransferOtherSide(monthly, debit), [credit]);
    expect(app.recordPlan(monthly, match: debit, otherSide: credit), isTrue);
    final transfer = app.transactions.single;
    expect(transfer.id, debit.id);
    expect(transfer.kind, TransactionKind.transfer);
    expect(app.hasImportedRecord(credit.id), isTrue);
    expect(app.goals.single.savedPaise, 3000000);
    final summary = summarize(app.transactions, due);
    expect(summary.expensePaise, 0);
    expect(summary.incomePaise, 0);
  });

  test('payout converts the imported credit, counts only interest and preserves goal progress', () {
    final app = book();
    expect(app.recordPlan(monthly), isTrue);
    expect(app.recordPlan(app.items.single), isTrue);
    expect(app.depositPayout(deposit), isNull);
    final bank = app.accounts.firstWhere((a) => a.id == 'cash');
    final credit = entry(
      'import-cash-payout',
      TransactionKind.income,
      6240000,
      'cash',
      'income',
      date: maturity,
    );
    app.addTransaction(credit);
    expect(
      app.recordDepositPayout(
        deposit,
        bank,
        receivedPaise: 6240000,
        date: maturity,
      ),
      isFalse,
    );
    expect(app.depositPayoutMatches(bank, maturity, 6240000), [credit]);
    expect(
      app.recordDepositPayout(
        deposit,
        bank,
        receivedPaise: 6240000,
        date: maturity,
        match: credit,
      ),
      isTrue,
    );
    expect(
      app.recordDepositPayout(
        deposit,
        bank,
        receivedPaise: 6240000,
        date: maturity,
      ),
      isFalse,
    );
    expect(accountBalance(deposit, app.transactions), 0);
    expect(accountBalance(bank, app.transactions), 240000);
    expect(app.depositPayout(deposit)?.amountPaise, 6240000);
    expect(summarize(app.transactions, maturity).incomePaise, 240000);
    expect(summarize(app.transactions, maturity).expensePaise, 0);
    expect(app.goals.single.savedPaise, 6000000);

    final purchase = entry(
      'Laptop purchase',
      TransactionKind.expense,
      -5800000,
      'cash',
      'expense',
      date: maturity,
    );
    app.addTransaction(purchase);
    expect(app.linkGoalPurchase(app.goals.single, purchase), isTrue);
    expect(app.goalPurchasedPaise(goal), 5800000);
    expect(summarize(app.transactions, maturity).expensePaise, 5800000);
    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    expect(restored.goalPurchasedPaise(goal), 5800000);
    expect(restored.depositPayout(deposit)?.amountPaise, 6240000);
  });

  testWidgets(
    'Reached opens contribution detail and Matured opens deposit detail',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(480, 1050));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final app = book();
      app.recordPlan(monthly);
      app.recordPlan(app.items.single);
      Widget host(Widget child) => AppScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: child),
      );
      await tester.pumpWidget(host(const GoalsScreen()));
      await tester.tap(find.text('Reached'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New laptop'));
      await tester.pumpAndSettle();
      expect(find.text('100%'), findsOneWidget);
      expect(find.text('Awaiting deposit payout'), findsOneWidget);
      expect(find.text('Contribution history'), findsOneWidget);
      expect(find.text('Laptop contribution'), findsNWidgets(2));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(host(const AccountsScreen()));
      expect(find.text('MATURED'), findsOneWidget);
      await tester.tap(find.text('Laptop RD'));
      await tester.pumpAndSettle();
      expect(find.text('Matured · Payout unconfirmed'), findsOneWidget);
      expect(find.text('Record payout'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
