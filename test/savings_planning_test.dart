import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/investment_funding.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/term_deposit.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/calendar_date_field.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/screens/accounts/accounts_screen.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/goal_detail/goal_detail_screen.dart';
import 'package:finance_app/ui/screens/add_goal/add_goal_screen.dart';
import 'package:finance_app/ui/screens/goals/goals_screen.dart';
import 'package:finance_app/ui/screens/planner/planner_screen.dart';
import 'package:finance_app/ui/screens/plan_editor/plan_editor.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

const fundingBank = LedgerAccount(
  id: 'hdfc',
  name: 'Savings',
  bankDetails: BankDetails(bankName: 'HDFC Bank'),
  kind: AccountKind.asset,
  ownerId: 'me',
);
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

  test('term presets clamp to the last calendar day of the target month', () {
    expect(nextMonth(DateTime(2025, 1, 31), 3, 31), DateTime(2025, 4, 30));
    expect(nextMonth(DateTime(2024, 8, 31), 6, 31), DateTime(2025, 2, 28));
    expect(nextMonth(DateTime(2024, 2, 29), 12, 29), DateTime(2025, 2, 28));
  });

  test(
    'classifying a legacy deposit preserves a paid maturity and linked history',
    () {
      final app = book();
      expect(app.recordPlan(monthly), isTrue);
      expect(app.recordPlan(app.items.single), isTrue);
      final cash = app.accounts.firstWhere((a) => a.id == 'cash');
      expect(
        app.recordDepositPayout(
          deposit,
          cash,
          receivedPaise: 6240000,
          date: maturity,
        ),
        isTrue,
      );
      final legacyBook = decodeBook(encodeBook(app), 'Fixture');
      addTearDown(legacyBook.dispose);
      final legacy = legacyBook.accounts.firstWhere((a) => a.id == deposit.id);
      expect(legacy.termDepositType, isNull);

      legacyBook.editAccount(
        legacy,
        legacy.name,
        legacy.openingPaise,
        icon: TermDepositType.recurring.icon,
        depositTerms: const DepositTerms(annualRateBasisPoints: 725),
      );

      final restored = decodeBook(encodeBook(legacyBook), 'Fixture');
      addTearDown(restored.dispose);
      final classified = restored.accounts.firstWhere(
        (a) => a.id == deposit.id,
      );
      expect(classified.termDepositType, TermDepositType.recurring);
      expect(restored.depositAnnualRate(classified), 725);
      expect(restored.accountMaturity(classified), maturity);
      expect(restored.goalForPlan(restored.items.single), goal.id);
      expect(restored.goalContributions(goal), hasLength(2));
      expect(restored.depositPayout(classified)?.amountPaise, 6240000);
      expect(summarize(restored.transactions, maturity).incomePaise, 240000);
    },
  );

  testWidgets('link an already-funded FD without creating another payment', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(fundingBank);
    const fd = LedgerAccount(
      id: 'funded-fd',
      name: 'Bank FD',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'fd',
      openingPaise: 250000,
    );
    app.addGoal(goal);
    app.addAccount(
      fd,
      funding: InvestmentFunding(
        sourceId: fundingBank.id,
        amountPaise: 250000,
        dueDate: DateTime.now(),
      ),
    );
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: GoalDetailScreen(id: goal.id, workspace: 'me'),
        ),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Link investment'));
    await tap(find.text(fd.name));
    expect(find.text('Link funded fixed deposit?'), findsOneWidget);
    await tap(find.widgetWithText(FilledButton, 'Link fixed deposit'));

    expect(app.transactions, isEmpty);
    expect(app.items.single.done, isTrue);
    expect(app.goals.single.savedPaise, fd.openingPaise);
    expect(find.text(fd.name), findsOneWidget);
    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    expect(restored.goalForFundedDeposit(fd), goal.id);
    expect(restored.goals.single.savedPaise, fd.openingPaise);
  });

  test('linking a funded FD does not count an attributed transfer twice', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(fundingBank);
    const fd = LedgerAccount(
      id: 'transfer-fd',
      name: 'Bank FD',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'fd',
    );
    app.addGoal(goal);
    app.addAccount(
      fd,
      funding: InvestmentFunding(
        sourceId: fundingBank.id,
        amountPaise: 250000,
        dueDate: DateTime.now(),
        goalId: goal.id,
      ),
    );
    expect(app.recordPlan(app.items.single), isTrue);
    expect(app.fundedFixedDepositPrincipal(fd), 250000);
    expect(
      app.linkFundedDeposit(
        fd,
        app.goals.single,
        expectedPrincipal: 250000,
        expectedPayments: const [],
      ),
      isTrue,
    );
    expect(app.goals.single.savedPaise, 250000);
    expect(app.goalContributions(goal), hasLength(1));
    expect(app.transactions, hasLength(1));
  });

  testWidgets('an unfunded FD asks for principal and a funding date', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    const fd = LedgerAccount(
      id: 'new-fd',
      name: 'New FD',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'fd',
    );
    app.addAccount(fd);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: const PlanEditor(PlanType.bill, fundingAccount: fd),
        ),
      ),
    );
    expect(find.text('Deposit principal'), findsOneWidget);
    expect(find.text('Funding date'), findsOneWidget);
    expect(find.text('One-time payment'), findsOneWidget);
    expect(find.text('Amount can change'), findsNothing);
    await tester.ensureVisible(find.widgetWithText(FilledButton, 'Save'));
    await tester.tap(find.widgetWithText(FilledButton, 'Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a positive amount'), findsOneWidget);
    expect(app.items, isEmpty);
  });

  test('FD funding is one-time even when a repeat interval is supplied', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(fundingBank);
    const fd = LedgerAccount(
      id: 'fd',
      name: 'Fixed deposit',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'fd',
    );
    expect(
      app.addAccount(
        fd,
        funding: InvestmentFunding(
          sourceId: fundingBank.id,
          amountPaise: 50000,
          dueDate: due,
        ),
      ),
      isTrue,
    );
    final plan = app.items.single;
    expect(plan.payment.preset, PaymentPreset.fd);
    expect(plan.repeats, isFalse);
    expect(app.transactions, isEmpty);
    expect(app.recordPlan(plan), isTrue);
    expect(app.items.single.done, isTrue);
    expect(app.recordPlan(app.items.single), isFalse);
    expect(app.transactions, hasLength(1));
  });

  test('FD also normalizes repeating custom schedules tied to its account', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(fundingBank);
    app.addAccount(
      const LedgerAccount(
        id: 'fd',
        name: 'Fixed deposit',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'fd',
      ),
    );
    app.saveItem(
      PlannerItem(
        id: 'custom-fd',
        workspace: 'me',
        type: PlanType.bill,
        title: 'Fund deposit',
        account: fundingBank.id,
        destinationAccount: 'fd',
        date: due,
        amount: 50000,
        interval: 1,
      ),
    );
    expect(app.items.single.repeats, isFalse);
  });

  testWidgets(
    'adding an RD names it from its bank and schedules its first payment',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(480, 1050));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      Widget host(Widget child) => BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: child),
      );
      app.addAccount(fundingBank);
      await tester.pumpWidget(host(const AccountsScreen()));
      Future<void> tap(Finder finder) async {
        await tester.ensureVisible(finder);
        await tester.tap(finder);
        await tester.pumpAndSettle();
      }

      await tap(find.byTooltip('Add account'));
      await tap(find.text('Investment'));
      await tap(
        find.byWidgetPredicate(
          (w) =>
              w is SheetSelectField<String> && w.labelText == 'Investment type',
        ),
      );
      await tap(find.text('Recurring deposit (RD)').last);
      await tap(find.byKey(const ValueKey('bank-picker')));
      await tester.enterText(
        find.widgetWithText(TextField, 'Search banks'),
        'HDFC',
      );
      await tester.pumpAndSettle();
      await tap(find.text('HDFC Bank'));
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Monthly investment amount'),
        '2000',
      );
      await tap(find.byType(CalendarDateField));
      await tap(find.text('OK'));
      await tap(find.widgetWithText(FilledButton, 'Add account'));

      final rd = app.accounts.singleWhere((a) => a.icon == 'rd');
      expect(rd.name, 'HDFC Bank · RD');
      expect(app.items.single.destinationAccount, rd.id);
      expect(app.items.single.amount, 200000);
      expect(app.items.single.interval, 1);
      expect(app.items.single.date, DateUtils.dateOnly(DateTime.now()));
      expect(app.transactions, isEmpty);
      await tap(find.text('Investments'));
      await tap(find.text(rd.name));
      expect(find.text('Planned payments'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(host(const PlannerScreen(PlanType.bill)));
      await tester.pumpAndSettle();
      expect(find.text(rd.name), findsOneWidget);
      expect(find.text('Confirm transfer'), findsOneWidget);
    },
  );

  testWidgets('only term deposits show maturity presets and interest fields', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: const AccountsScreen()),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.byTooltip('Add account'));
    expect(find.text('Maturity date'), findsNothing);
    await tap(find.text('Investment'));
    expect(find.text('Maturity date'), findsNothing);
    await tap(
      find.byWidgetPredicate(
        (w) =>
            w is SheetSelectField<String> && w.labelText == 'Investment type',
      ),
    );
    await tap(find.text('Fixed deposit (FD)').last);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Account name'),
      'Deposit fixture',
    );
    await tap(find.text('3 months'));
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Annual interest rate (optional)'),
      '7.25',
    );
    await tap(find.widgetWithText(FilledButton, 'Add account'));

    final created = app.accounts.singleWhere(
      (a) => a.name == 'Deposit fixture',
    );
    final now = DateTime.now();
    expect(created.termDepositType, TermDepositType.fixed);
    expect(app.accountMaturity(created), nextMonth(now, 3, now.day));
    expect(app.depositAnnualRate(created), 725);
    expect(app.transactions, isEmpty);

    await tap(find.text('Investments'));
    await tap(find.text('Deposit fixture'));
    expect(find.text('7.25%'), findsOneWidget);
    await tap(find.byTooltip('Edit account'));
    await tap(find.text('6 months'));
    await tap(find.text('Custom date'));
    await tap(find.byType(CalendarDateField));
    expect(find.byType(DatePickerDialog), findsOneWidget);
    await tap(find.text('Cancel'));
    await tap(find.widgetWithText(FilledButton, 'Save'));
    final edited = app.accounts.singleWhere((a) => a.id == created.id);
    expect(app.accountMaturity(edited), nextMonth(now, 6, now.day));
    expect(app.depositAnnualRate(edited), 725);
  });

  test(
    'RD timeline uses confirmed dated transfers and estimates each instalment',
    () {
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      const rd = LedgerAccount(
        id: 'typed-rd',
        name: 'RD',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'rd',
      );
      final asOf = DateTime(2026, 1, 1);
      app.addAccount(
        rd,
        depositTerms: DepositTerms(maturity: asOf, annualRateBasisPoints: 1000),
      );
      for (final (id, date, from) in [
        ('first', DateTime(2025, 1, 1), 'cash'),
        ('second', DateTime(2025, 7, 2), 'cash'),
        ('adjustment', DateTime(2025, 1, 1), 'equity'),
        ('future', DateTime(2026, 1, 2), 'cash'),
      ]) {
        app.addTransaction(
          entry(id, TransactionKind.transfer, 100000, rd.id, from, date: date),
        );
      }
      final progress = app.recurringDepositProgress(rd, asOf);
      expect(progress.instalments.map((entry) => entry.record.id), [
        'second',
        'first',
      ]);
      expect(progress.principalPaise, 200000);
      expect(progress.interestPaise, 15014);
      expect(app.transactions, hasLength(4));
    },
  );

  test(
    'gold goals use only confirmed weight and persist independently of rupees',
    () {
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      const goldGoal = Goal(
        id: 'gold-target',
        workspaceId: 'me',
        title: 'Save 100 grams',
        targetPaise: 0,
        savedPaise: 0,
        detail: '',
        targetGoldMg: 100000,
      );
      app.addGoal(goldGoal);
      app.contribute(app.goals.single, 2000);
      final funded = app.addAccount(
        const LedgerAccount(
          id: 'investment',
          name: 'Gold holding',
          kind: AccountKind.asset,
          ownerId: 'me',
          icon: 'digital-gold',
        ),
        funding: InvestmentFunding(
          sourceId: 'cash',
          amountPaise: 900000,
          dueDate: due,
          goalId: goldGoal.id,
        ),
      );
      expect(funded, isTrue);
      expect(app.recordPlan(app.items.single), isTrue);
      expect(app.goals.single.savedGoldMg, 2000);
      expect(app.recordPlan(app.items.single, goldMg: 1500), isTrue);

      final restored = decodeBook(encodeBook(app), 'Fixture');
      addTearDown(restored.dispose);
      final result = restored.goals.single;
      expect(result.targetGoldMg, 100000);
      expect(result.savedGoldMg, 3500);
      expect(result.savedPaise, 0);
      expect(restored.goalContributions(result).first.link.goldMg, 1500);
      expect(restored.ledger.goalsFor('me'), isEmpty);
      expect(restored.goalForPlan(restored.items.single), goldGoal.id);
    },
  );

  testWidgets('Add goal offers a weight target and shows progress in grams', (
    tester,
  ) async {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    Widget host(Widget screen) => BookScope(
      controller: app,
      child: MaterialApp(theme: buildTheme(), home: screen),
    );
    await tester.pumpWidget(host(const AddGoalScreen()));
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Goal name'),
      'Save gold',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Target amount'),
      '900',
    );
    await tap(find.text('Track gold in grams'));
    expect(find.text('Gold goal'), findsOneWidget);
    expect(find.text('Gadget'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Target weight (g)'),
      '100',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Gold saved so far (g)'),
      '2.5',
    );
    await tap(find.text('Track gold in grams'));
    expect(find.text('900'), findsOneWidget);
    await tap(find.text('Track gold in grams'));
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    await tap(find.widgetWithText(FilledButton, 'Create goal'));
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(host(const GoalsScreen()));
    expect(find.text('Goal: 100 g'), findsOneWidget);
    expect(find.text('2.5 g saved'), findsOneWidget);
  });

  testWidgets('edit an RD-linked goal and keep its confirmed contribution', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = book();
    expect(app.recordPlan(monthly), isTrue);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: GoalDetailScreen(id: goal.id, workspace: 'me'),
        ),
      ),
    );

    await tester.tap(find.byTooltip('Edit goal'));
    await tester.pumpAndSettle();
    final name = find.widgetWithText(TextFormField, 'Goal name');
    expect(tester.widget<TextFormField>(name).controller!.text, goal.title);
    expect(find.text('Saved so far'), findsOneWidget);
    await tester.enterText(name, 'Laptop upgrade');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Target amount'),
      '80000',
    );
    await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
    await tester.pumpAndSettle();

    final revised = app.goals.single;
    expect(revised.id, goal.id);
    expect(revised.title, 'Laptop upgrade');
    expect(revised.targetPaise, 8000000);
    expect(revised.savedPaise, 3000000);
    expect(app.goalForPlan(app.items.single), goal.id);
    expect(app.goalContributions(revised), hasLength(1));
    expect(find.text('Laptop upgrade'), findsOneWidget);
  });

  test('editing the target can reopen a gold goal and preserve its weight', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addGoal(
      const Goal(
        id: 'gold-edit',
        workspaceId: 'me',
        title: 'Gold savings',
        savedPaise: 0,
        targetPaise: 0,
        detail: '',
        icon: 'gold',
        targetGoldMg: 50000,
        savedGoldMg: 50000,
      ),
    );
    final reached = app.goals.single;
    expect(reached.completed, isTrue);
    expect(
      app.editGoal(
        reached,
        title: reached.title,
        target: 100000,
        note: 'Long-term target',
        icon: reached.icon,
        targetDate: null,
      ),
      isTrue,
    );

    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    final edited = restored.goals.single;
    expect(edited.targetGoldMg, 100000);
    expect(edited.savedGoldMg, 50000);
    expect(edited.savedPaise, 0);
    expect(edited.active, isTrue);
    expect(edited.reachedDate, isNull);
  });

  testWidgets('link an RD from either detail screen and save the link', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(fundingBank);
    const rd = LedgerAccount(
      id: 'link-rd',
      name: 'Goal RD',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'rd',
    );
    app.addGoal(goal);
    expect(
      app.addAccount(
        rd,
        funding: InvestmentFunding(
          sourceId: fundingBank.id,
          amountPaise: 20000,
          dueDate: DateTime.now(),
        ),
      ),
      isTrue,
    );

    Widget host(Widget screen) => BookScope(
      controller: app,
      child: MaterialApp(theme: buildTheme(), home: screen),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      host(AccountDetailScreen(accountId: rd.id, workspaceId: 'me')),
    );
    await tap(find.text('Link to goal'));
    await tap(find.text(goal.title).last);
    expect(find.text(goal.title), findsWidgets);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(app.goalForPlan(app.items.single), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pumpWidget(
      host(GoalDetailScreen(id: goal.id, workspace: 'me')),
    );
    await tap(find.text('Link investment'));
    await tap(find.text(rd.name));
    await tap(find.widgetWithText(FilledButton, 'Save'));
    expect(app.goalForPlan(app.items.single), goal.id);
    expect(find.text('Funding accounts'), findsOneWidget);
    expect(find.text(rd.name), findsOneWidget);
  });

  testWidgets('unused RD can be deleted with its unrecorded funding plan', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(480, 1050));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(fundingBank);
    const rd = LedgerAccount(
      id: 'unused-rd',
      name: 'Unused RD',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'rd',
      bankDetails: BankDetails(
        bankName: 'HDFC Bank',
        accountNumber: '9123456789',
      ),
    );
    app.addGoal(goal);
    app.addAccount(
      rd,
      funding: InvestmentFunding(
        sourceId: fundingBank.id,
        amountPaise: 50000,
        dueDate: due,
        goalId: goal.id,
      ),
    );
    expect(app.goalForPlan(app.items.single), goal.id);
    expect(
      app.deleteAccount(rd),
      isFalse,
      reason: 'Removing a plan needs confirmation',
    );
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: const AccountsScreen()),
      ),
    );

    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await tap(find.text('Investments'));
    await tap(find.text(rd.name));
    expect(find.byTooltip('Adjust balance'), findsNothing);
    expect(find.text('Bank details'), findsNothing);
    expect(find.text('Add record'), findsNothing);
    await tap(find.byTooltip('Edit account'));
    expect(find.text('Tile color'), findsNothing);
    expect(find.text('Provider bank'), findsOneWidget);
    expect(find.text('Account number'), findsNothing);
    await tap(find.byTooltip('Delete account'));
    expect(
      find.textContaining('removes its unrecorded funding plan'),
      findsOneWidget,
    );
    await tap(find.text('Cancel'));
    expect(app.items, hasLength(1));
    await tap(find.byTooltip('Delete account'));
    await tap(find.text('Delete'));
    expect(app.accounts.contains(rd), isFalse);
    expect(app.items, isEmpty);
    expect(app.goals.single.id, goal.id);
    expect(app.transactions, isEmpty);
  });

  test('confirmed RD instalments prevent deletion', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(fundingBank);
    const rd = LedgerAccount(
      id: 'paid-rd',
      name: 'Paid RD',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'rd',
    );
    app.addAccount(
      rd,
      funding: InvestmentFunding(
        sourceId: fundingBank.id,
        amountPaise: 50000,
        dueDate: due,
      ),
    );
    expect(app.recordPlan(app.items.single), isTrue);
    final plans = app.pendingFundingPlansForDeletion(rd);
    expect(app.deleteAccount(rd, confirmedFundingPlans: plans), isFalse);
    expect(app.accounts.contains(rd), isTrue);
    expect(app.transactions, hasLength(1));
    expect(app.items, hasLength(1));
  });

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
      Widget host(Widget child) => BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: child),
      );
      await tester.pumpWidget(host(const GoalsScreen()));
      await tester.tap(find.text('Reached'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('New laptop'));
      await tester.pumpAndSettle();
      expect(find.text('100% of ₹60,000'), findsOneWidget);
      expect(find.text('Awaiting deposit payout'), findsOneWidget);
      expect(find.text('Contribution history'), findsOneWidget);
      expect(find.text('Laptop contribution'), findsNWidgets(2));

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(host(const AccountsScreen()));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Investments'));
      await tester.pumpAndSettle();
      expect(find.text('Matured'), findsOneWidget);
      await tester.tap(find.text('Matured'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('Laptop RD'));
      await tester.tap(find.text('Laptop RD'));
      await tester.pumpAndSettle();
      expect(find.text('Matured · Payout unconfirmed'), findsOneWidget);
      expect(find.text('Record payout'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
