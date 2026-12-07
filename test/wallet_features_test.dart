import 'package:flutter/material.dart' hide Split;
import 'package:flutter_test/flutter_test.dart';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/debts/debts_screen.dart';
import 'package:finance_app/ui/screens/more/more_screen.dart';
import 'package:finance_app/ui/screens/planner/plan_presentation.dart';
import 'package:finance_app/ui/theme.dart';

void main() {
  setUp(() => kUseGoogleFonts = false);

  test('multi-posting transaction amountPaise sums positive postings', () {
    final t = LedgerTransaction(
      id: 'split-1',
      workspaceId: 'me',
      title: 'Split payment',
      date: DateTime(2026, 11, 1),
      kind: TransactionKind.expense,
      postings: const [
        Posting('bank', -60000),
        Posting('cash', -40000),
        Posting('expense', 100000),
      ],
    );
    expect(t.amountPaise, 100000);
  });

  test('netSharedBalance subtracts refunded shared expenses', () {
    final shared = [
      LedgerTransaction(
        id: 'e1',
        workspaceId: 'together',
        title: 'Dinner',
        date: DateTime(2026, 11, 1),
        kind: TransactionKind.expense,
        split: const Split(paidByMe: true, myShareBps: 5000),
        postings: const [Posting('shared', -10000), Posting('expense', 10000)],
      ),
      LedgerTransaction(
        id: 'r1',
        refundOf: 'e1',
        workspaceId: 'together',
        title: 'Refund · Dinner',
        date: DateTime(2026, 11, 2),
        kind: TransactionKind.expense,
        split: const Split(paidByMe: true, myShareBps: 5000),
        postings: const [Posting('shared', 4000), Posting('expense', -4000)],
      ),
    ];
    expect(netSharedBalance(shared, const []), 3000);
  });

  test(
    'PlannerItem.advance preserves month-end anchor when anchorDay == 0',
    () {
      final jan31 = PlannerItem(
        id: 'b1',
        workspace: 'me',
        type: PlanType.bill,
        title: 'Rent',
        amount: 100000,
        date: DateTime(2026, 1, 31),
        interval: 1,
      );
      final feb = jan31.advance();
      expect(feb.date, DateTime(2026, 2, 28));
      final mar = feb.advance();
      expect(mar.date, DateTime(2026, 3, 31));
    },
  );

  test('record and opening balance adjustments reach the target', () {
    final repo = InMemoryLedger()
      ..addAccount(
        const LedgerAccount(
          id: 'bank',
          name: 'HDFC',
          kind: AccountKind.asset,
          ownerId: 'me',
          openingPaise: 10000,
        ),
      );
    final app = AppController(repo: repo, local: true);
    app.reconcileAccountBalance(
      app.accounts.first,
      expectedBalance: 10000,
      targetPaise: 15000,
      mode: BalanceAdjustmentMode.record,
    );
    expect(accountBalance(app.accounts.first, app.transactions), 15000);
    expect(app.transactions.length, 1);

    app.reconcileAccountBalance(
      app.accounts.first,
      expectedBalance: 15000,
      targetPaise: 20000,
      mode: BalanceAdjustmentMode.opening,
    );
    expect(accountBalance(app.accounts.first, app.transactions), 20000);
    expect(app.transactions.length, 1);
    expect(app.accounts.first.openingPaise, 15000);

    const card = LedgerAccount(
      id: 'cc',
      name: 'ICICI Coral',
      kind: AccountKind.liability,
      ownerId: 'me',
      openingPaise: -25000,
      icon: 'card',
    );
    app.addAccount(card);
    app.reconcileAccountBalance(
      card,
      expectedBalance: -25000,
      targetPaise: -30000,
      mode: BalanceAdjustmentMode.record,
    );
    expect(accountBalance(card, app.transactions), -30000);
  });

  test('debts lifecycle and local_book round-trip', () {
    final repo = InMemoryLedger()
      ..addAccount(
        const LedgerAccount(
          id: 'cash',
          name: 'Cash',
          kind: AccountKind.asset,
          ownerId: 'me',
          openingPaise: 50000,
          icon: 'cash',
          colorValue: 0xFFE89D3C,
        ),
      );
    final app = AppController(repo: repo, local: true);
    final debt = Debt(
      id: 'd1',
      workspaceId: 'me',
      kind: DebtKind.lent,
      person: 'Athirah',
      amountPaise: 10000,
      date: DateTime(2026, 11, 1),
      note: 'Credit Card Bill',
      accountId: 'cash',
    );
    app.addDebt(debt, postToAccount: true);
    expect(accountBalance(app.accounts.first, app.transactions), 40000);

    app.repayDebt(app.debts.first, 4000, accountId: 'cash');
    expect(app.debts.first.remainingPaise, 6000);
    expect(accountBalance(app.accounts.first, app.transactions), 44000);

    app.forgiveDebt(app.debts.first);
    expect(app.debts.first.status, DebtStatus.forgiven);
    expect(app.debts.first.isClosed, isTrue);

    final restored = decodeBook(encodeBook(app), 'Test');
    expect(restored.accounts.first.colorValue, 0xFFE89D3C);
    expect(restored.debts.length, 1);
    expect(restored.debts.first.status, DebtStatus.forgiven);
  });

  testWidgets('DebtsScreen shows Active and Closed tabs', (tester) async {
    final app = AppController(repo: InMemoryLedger(), local: true);
    app.addDebt(
      Debt(
        id: 'd1',
        workspaceId: 'me',
        kind: DebtKind.lent,
        person: 'Vanarosa',
        amountPaise: 5000,
        date: DateTime(2026, 8, 6),
        status: DebtStatus.repaid,
        repaidPaise: 5000,
        closedDate: DateTime(2026, 8, 6),
      ),
    );
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: const MaterialApp(home: DebtsScreen()),
      ),
    );
    expect(find.text('Track what you lent and borrowed'), findsOneWidget);
    await tester.tap(find.text('Closed'));
    await tester.pumpAndSettle();
    expect(find.text('VANAROSA OWES ME'), findsOneWidget);
    expect(find.text('Repaid'), findsOneWidget);
  });

  testWidgets('Debt Records lists linked records and reopens a debt', (
    tester,
  ) async {
    final repo = InMemoryLedger()
      ..addAccount(
        const LedgerAccount(
          id: 'hdfc',
          name: 'HDFC Bank',
          kind: AccountKind.asset,
          ownerId: 'me',
          openingPaise: 100000,
        ),
      );
    final app = AppController(repo: repo, local: true);
    app.addDebt(
      Debt(
        id: 'd1',
        workspaceId: 'me',
        kind: DebtKind.lent,
        person: 'Vanarosa',
        amountPaise: 50000,
        date: DateTime(2026, 8, 5),
        accountId: 'hdfc',
      ),
      postToAccount: true,
    );
    expect(app.repayDebt(app.debts.first, 50000, accountId: 'hdfc'), isTrue);
    expect(app.debts.first.status, DebtStatus.repaid);
    expect(app.recordsForDebt(app.debts.first), hasLength(2));

    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: const MaterialApp(home: DebtsScreen()),
      ),
    );
    await tester.tap(find.text('Closed'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('VANAROSA OWES ME'));
    await tester.pumpAndSettle();

    expect(find.text('Debt Records'), findsOneWidget);
    expect(find.text('Total:'), findsOneWidget);
    expect(find.text('Vanarosa → Me : Lent - Vanarosa'), findsOneWidget);
    expect(find.text('Me → Vanarosa : Lent - Vanarosa'), findsOneWidget);

    await tester.tap(find.byTooltip('More options'));
    await tester.pumpAndSettle();
    expect(find.text('Delete debt'), findsOneWidget);
    await tester.tap(find.text('Move to active debts'));
    await tester.pumpAndSettle();
    expect(app.debts.first.isClosed, isFalse);
    expect(app.debts.first.closedDate, isNull);
  });

  testWidgets('AccountDetailScreen opens balance adjustment modal', (
    tester,
  ) async {
    final repo = InMemoryLedger()
      ..addAccount(
        const LedgerAccount(
          id: 'kotak',
          name: 'Kotak Mahindra Bank',
          kind: AccountKind.asset,
          ownerId: 'me',
          openingPaise: 2222,
        ),
      );
    final app = AppController(repo: repo, local: true);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: const MaterialApp(
          home: AccountDetailScreen(accountId: 'kotak', workspaceId: 'me'),
        ),
      ),
    );
    expect(find.text('Kotak Mahindra Bank'), findsOneWidget);
    await tester.tap(find.byTooltip('Adjust balance'));
    await tester.pumpAndSettle();
    expect(find.text('Adjust balance'), findsOneWidget);
    expect(find.text('Record balance adjustment'), findsOneWidget);
    expect(find.text('Change opening balance'), findsOneWidget);
  });

  testWidgets('More includes all Planning tools and Settings', (tester) async {
    final app = AppController(repo: InMemoryLedger(), local: true);
    addTearDown(app.dispose);
    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Open menu'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.descendant(of: find.byType(Drawer), matching: find.text('Others')),
      200,
      scrollable: find
          .descendant(
            of: find.byType(Drawer),
            matching: find.byType(Scrollable),
          )
          .first,
    );
    await tester.tap(
      find.descendant(of: find.byType(Drawer), matching: find.text('Others')),
    );
    await tester.pumpAndSettle();
    await tester.pumpAndSettle();

    final moreScroll = find.descendant(
      of: find.byType(MoreScreen),
      matching: find.byType(Scrollable),
    );
    for (final e in planLabels.entries.where((e) => e.key != PlanType.bill)) {
      await tester.scrollUntilVisible(
        find.text(e.value),
        160,
        scrollable: moreScroll,
      );
      expect(find.text(e.value), findsOneWidget);
    }
    await tester.scrollUntilVisible(
      find.text('Settings'),
      -180,
      scrollable: moreScroll,
    );
    await tester.tap(find.text('Settings'));
    await tester.pumpAndSettle();
    expect(find.text('Settings'), findsOneWidget);
  });

  testWidgets('Appearance switches between light and dark and persists', (
    tester,
  ) async {
    final app = decodeBook(null, 'Theme fixture');
    expect(app.appearance, 'system');
    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pump();

    app.setAppearance('dark');
    await tester.pump();
    expect(K.light, isFalse);
    expect(
      Theme.of(tester.element(find.byType(Shell))).brightness,
      Brightness.dark,
    );

    app.setAppearance('light');
    await tester.pump();
    expect(K.light, isTrue);
    expect(
      Theme.of(tester.element(find.byType(Shell))).brightness,
      Brightness.light,
    );

    final restored = decodeBook(encodeBook(app), 'Restored theme');
    expect(restored.appearance, 'light');
    app.setAppearance('nonsense');
    expect(app.appearance, 'system');
    K.light = false;
  });
}
