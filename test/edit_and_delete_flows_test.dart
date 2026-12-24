import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/gold_loan.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/loan_fields.dart';
import 'package:finance_app/ui/screens/account_detail/edit_account_screen.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/screens/add_goal/add_goal_screen.dart';
import 'package:finance_app/ui/screens/debt_records/debt_records_page.dart';
import 'package:finance_app/ui/screens/goal_detail/goal_detail_screen.dart';
import 'package:finance_app/ui/screens/gold_loans/gold_loans_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

const _goal = Goal(
  id: 'laptop',
  workspaceId: 'me',
  title: 'New laptop',
  savedPaise: 100000,
  targetPaise: 6000000,
  detail: '',
);
final _due = DateTime(2025, 2, 1);
final _plan = PlannerItem(
  id: 'monthly',
  workspace: 'me',
  type: PlanType.bill,
  title: 'Laptop contribution',
  amount: 300000,
  date: _due,
  account: 'cash',
  destinationAccount: 'rd',
  interval: 1,
);

AppController _book() {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  app.addAccount(
    const LedgerAccount(
      id: 'rd',
      name: 'Laptop RD',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'invest',
    ),
  );
  return app;
}

AppController _reopen(AppController app) {
  final next = decodeBook(encodeBook(app), 'Fixture');
  addTearDown(next.dispose);
  return next;
}

Future<void> _open(WidgetTester tester, AppController app, Widget page) async {
  tester.view.physicalSize = const Size(420, 2400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  Navigator.of(context)
                      .push(MaterialPageRoute<void>(builder: (_) => page)),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

int _balance(AppController app, String id) => accountBalance(
  app.accounts.firstWhere((a) => a.id == id),
  app.transactions,
);

void main() {
  setUp(() => kUseGoogleFonts = false);

  group('goals', () {
    test('deleting a goal keeps its money and does not ask to pay again', () {
      final app = _book()
        ..addGoal(_goal)
        ..saveItem(_plan, goalId: _goal.id);
      expect(app.recordPlan(_plan), isTrue);
      final next = app.items.single;
      final undo = app.deleteGoal(app.allGoals.single);
      expect(undo, isNotNull);
      final saved = _reopen(app);
      expect(saved.allGoals, isEmpty);
      expect(saved.transactions, hasLength(1));
      expect(saved.accounts.any((a) => a.id == 'rd'), isTrue);
      expect(saved.items.single.date, next.date);
      expect(saved.goalForPlan(saved.items.single), isNull);

      undo!();
      final back = _reopen(app);
      expect(back.allGoals.single.savedPaise, 400000);
      expect(back.goalForPlan(back.items.single), _goal.id);
      expect(app.deleteGoal(app.allGoals.single), isNotNull);
      expect(app.deleteGoal(_goal), isNull);
    });

    test('editing what was saved leaves linked payments on top', () {
      final app = _book()
        ..addGoal(_goal)
        ..saveItem(_plan, goalId: _goal.id);
      app.recordPlan(_plan);
      final goal = app.allGoals.single;
      expect(app.enteredGoalSaving(goal), 100000);
      bool save(int saved) => app.editGoal(
        app.allGoals.single,
        title: goal.title,
        target: goal.targetPaise,
        note: '',
        icon: goal.icon,
        targetDate: null,
        saved: saved,
      );
      expect(save(-1), isFalse);
      expect(save(250000), isTrue);
      expect(_reopen(app).allGoals.single.savedPaise, 550000);
      expect(save(6000000), isTrue);
      expect(app.allGoals.single.reachedDate, isNotNull);
      expect(save(100000), isTrue);
      expect(app.allGoals.single.reachedDate, isNull);
    });

    testWidgets('a goal is deleted from its page and can be undone', (
      tester,
    ) async {
      final app = _book()..addGoal(_goal);
      await _open(tester, app, GoalDetailScreen(id: _goal.id, workspace: 'me'));
      await tester.tap(find.byTooltip('Delete goal'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Your money does not move'), findsOneWidget);
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(app.allGoals, isEmpty);
      expect(find.text('Open'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(app.allGoals.single.title, 'New laptop');
    });

    testWidgets('the edit form shows and saves the starting amount', (
      tester,
    ) async {
      final app = _book()..addGoal(_goal);
      await _open(tester, app, AddGoalScreen(existing: app.allGoals.single));
      final field = find.widgetWithText(TextFormField, 'Saved so far');
      expect(field, findsOneWidget);
      expect(
        tester
            .widget<TextFormField>(field)
            .controller!
            .text
            .replaceAll(',', ''),
        '1000.00',
      );
      await tester.enterText(field, '2500');
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(app.allGoals.single.savedPaise, 250000);
    });
  });

  group('debts', () {
    Debt add(AppController app, {String? account = 'cash'}) {
      app.addDebt(
        Debt(
          id: 'd1',
          workspaceId: 'me',
          kind: DebtKind.lent,
          person: 'Asha',
          amountPaise: 50000,
          date: DateTime(2025, 8, 5),
          accountId: account,
        ),
        postToAccount: account != null,
      );
      return app.debts.single;
    }

    bool edit(
      AppController app, {
      String person = 'Asha',
      int amount = 50000,
      DateTime? date,
      String? account = 'cash',
    }) => app.editDebt(
      app.debts.single,
      person: person,
      amountPaise: amount,
      date: date ?? DateTime(2025, 8, 5),
      dueDate: DateTime(2025, 12, 1),
      note: 'Trip',
      accountId: account,
    );

    test('the record made with a debt follows its new details', () {
      final app = _book(), start = _balance(app, 'cash');
      add(app);
      expect(
        edit(app, person: 'Ravi', amount: 70000, date: DateTime(2025, 8, 9)),
        isTrue,
      );
      final next = _reopen(app), record = next.transactions.single;
      expect(next.debts.single.person, 'Ravi');
      expect(next.debts.single.dueDate, DateTime(2025, 12, 1));
      expect(record.title, 'Lent to Ravi');
      expect(record.date, DateTime(2025, 8, 9));
      expect(_balance(next, 'cash'), start - 70000);
    });

    test('changing, clearing and choosing the account moves the money', () {
      final app = _book(), start = _balance(app, 'cash');
      add(app);
      app.addAccount(
        const LedgerAccount(
          id: 'bank',
          name: 'Bank',
          kind: AccountKind.asset,
          ownerId: 'me',
        ),
      );
      expect(edit(app, account: 'bank'), isTrue);
      expect(_balance(app, 'cash'), start);
      expect(_balance(app, 'bank'), -50000);
      expect(edit(app, account: null), isTrue);
      expect(app.transactions, isEmpty);
      expect(app.debts.single.accountId, isNull);
      expect(edit(app), isTrue);
      expect(app.transactions, hasLength(1));
      expect(_balance(app, 'cash'), start - 50000);
      expect(app.debts, hasLength(1));
    });

    test(
      'the amount cannot go below what is repaid, and closes when equal',
      () {
        final app = _book();
        add(app);
        app.repayDebt(app.debts.single, 20000, accountId: 'cash');
        expect(app.debts.single.repaidPaise, 20000);
        expect(edit(app, amount: 10000), isFalse);
        expect(edit(app, amount: 20000), isTrue);
        expect(app.debts.single.status, DebtStatus.repaid);
        expect(app.debts.single.closedDate, isNotNull);
        expect(edit(app, amount: 30000), isTrue);
        expect(app.debts.single.status, DebtStatus.active);
        expect(app.debts.single.closedDate, isNull);
        expect(app.debts.single.repaidPaise, 20000);
      },
    );

    testWidgets('a debt is edited from its page', (tester) async {
      final app = _book();
      final debt = add(app);
      await _open(tester, app, DebtRecordsPage(debtId: debt.id));
      await tester.tap(find.byTooltip('Edit debt'));
      await tester.pumpAndSettle();
      expect(find.text('Edit debt'), findsOneWidget);
      expect(find.text('Asha'), findsWidgets);
      await tester.enterText(
        find.widgetWithText(TextField, 'Asha').first,
        'Meena',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      expect(app.debts.single.person, 'Meena');
      expect(app.transactions.single.title, 'Lent to Meena');
    });
  });

  group('gold loans', () {
    final opening = DateTime(2025, 1, 1);
    GoldLoan pledge({String id = 'pledge', int amount = 1000000}) => GoldLoan(
      id: id,
      borrower: 'Borrower A',
      lender: 'Test lender',
      opening: amount,
      unpaid: 0,
      terms: [PledgeTerms(opening, 900, opening, DateTime(2026, 1, 1))],
    );
    GoldLoan fixed(GoldLoan loan, {int? amount, String? lender}) =>
        loan.corrected(
          borrower: loan.borrower,
          lender: lender ?? loan.lender,
          branch: 'Branch A',
          reference: 'R-1',
          started: loan.startDate,
          pieces: loan.pieces,
          opening: amount ?? loan.opening,
          unpaid: loan.unpaid,
          terms: loan.terms,
        );

    test('a pledge is corrected, then kept once it has payments', () {
      final app = _book();
      expect(app.createGoldLoan(pledge()), isTrue);
      final loan = app.goldLoans.single;
      expect(app.editGoldLoan(loan, fixed(loan, amount: 0)), isFalse);
      expect(
        app.editGoldLoan(loan, fixed(loan, amount: 900000, lender: 'Bank B')),
        isTrue,
      );
      final next = _reopen(app);
      expect(next.goldLoans.single.lender, 'Bank B');
      expect(next.goldLoans.single.branch, 'Branch A');
      expect(_balance(next, 'pledge'), -900000);
      expect(app.editGoldLoan(loan, fixed(loan)), isFalse);

      expect(
        app.payGoldLoan(
          app.goldLoans.single,
          from: 'cash',
          payer: 'Payer',
          date: DateTime(2025, 2, 1),
          amount: 100000,
          interest: 10000,
        ),
        isTrue,
      );
      expect(app.goldLoanDeletionBlock(app.goldLoans.single), isNotNull);
      expect(app.deleteGoldLoan(app.goldLoans.single), isFalse);
    });

    test('a pledge without payments is deleted with its account', () {
      final app = _book()..createGoldLoan(pledge());
      expect(app.deleteGoldLoan(app.goldLoans.single), isTrue);
      final next = _reopen(app);
      expect(next.goldLoans, isEmpty);
      expect(next.accounts.any((a) => a.id == 'pledge'), isFalse);
    });

    test('a pledge takes over a plain loan account that has no records', () {
      const plain = LedgerAccount(
        id: 'plain',
        name: 'Gold loan',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'loan',
        openingPaise: -1000000,
        bankDetails: BankDetails(accountType: 'Gold loan'),
      );
      final app = _book()..addAccount(plain);
      final account = app.accounts.firstWhere((a) => a.id == 'plain');
      expect(app.createGoldLoan(pledge(), replacing: account), isTrue);
      expect(app.accounts.any((a) => a.id == 'plain'), isFalse);
      expect(app.goldLoans, hasLength(1));
    });

    testWidgets('gold loan opens the pledge form from the loan form', (
      tester,
    ) async {
      final app = _book();
      await _open(
        tester,
        app,
        const AddAccountScreen(
          initialType: 'loan',
          loanDetails: BankDetails(
            accountType: 'Personal loan',
            bankName: 'HDFC Bank',
            accountNumber: 'REF-7',
          ),
        ),
      );
      Future<void> pick(String type) async {
        await tester.tap(find.byType(LoanTypeField));
        await tester.pumpAndSettle();
        await tester.tap(find.text(type).last);
        await tester.pumpAndSettle();
      }

      await pick('Gold loan');
      expect(find.byType(PledgeForm), findsOneWidget);
      expect(find.byType(AddAccountScreen), findsNothing);
      expect(find.text('HDFC Bank'), findsWidgets);
      expect(find.text('REF-7'), findsOneWidget);

      await pick('Personal loan');
      expect(find.byType(PledgeForm), findsNothing);
      expect(find.byType(AddAccountScreen), findsOneWidget);
      expect(find.text('HDFC Bank'), findsWidgets);
      expect(find.text('REF-7'), findsOneWidget);
    });
  });

  testWidgets('an investment shows its planned payment while editing', (
    tester,
  ) async {
    final app = _book()..saveItem(_plan);
    await _open(
      tester,
      app,
      EditAccountScreen(account: app.accounts.firstWhere((a) => a.id == 'rd')),
    );
    expect(find.text('Laptop contribution'), findsOneWidget);
  });
}
