import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/loan_fields.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/account_detail/edit_account_screen.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/screens/debt_form/debt_form_page.dart';
import 'package:finance_app/ui/screens/plan_editor/plan_editor.dart';
import 'package:finance_app/ui/screens/accounts/accounts_screen.dart';
import 'package:finance_app/ui/screens/debts/debts_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('a deposit plan with no eligible bank offers account setup', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    const deposit = LedgerAccount(
      id: 'fd',
      name: 'Fixed deposit',
      kind: AccountKind.asset,
      ownerId: 'me',
      icon: 'fd',
      bankDetails: BankDetails(bankName: 'HDFC Bank'),
    );
    app.addAccount(deposit);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: const PlanEditor(PlanType.bill, fundingAccount: deposit),
        ),
      ),
    );
    expect(find.text('No eligible accounts'), findsOneWidget);
    await _tap(tester, find.text('Add an account at HDFC Bank'));
    expect(find.byType(AddAccountScreen), findsOneWidget);
  });

  testWidgets(
    'Debts and loans lists loan accounts and opens the same Add loan screen',
    (tester) async {
      kUseGoogleFonts = false;
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      app.addAccount(
        const LedgerAccount(
          id: 'home-loan',
          name: 'HDFC Bank home loan',
          kind: AccountKind.liability,
          ownerId: 'me',
          openingPaise: -250000000,
          icon: 'loan',
          bankDetails: BankDetails(
            bankName: 'HDFC Bank',
            accountType: 'Home loan',
          ),
        ),
      );
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(theme: buildTheme(), home: const DebtsScreen()),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Loans'), findsWidgets);
      expect(find.text('HDFC Bank home loan'), findsOneWidget);

      await _tap(tester, find.text('Add loan'));
      expect(find.text('New account'), findsOneWidget);
      expect(find.byType(LoanFields), findsOneWidget);

      // Verify searchable bottom-sheet picker for Loan type.
      await _tap(tester, find.byKey(const ValueKey('loan-type')));
      expect(find.byKey(const ValueKey('sheet-select-search')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('sheet-select-search')),
        'Education',
      );
      await tester.pumpAndSettle();
      await _tap(tester, find.text('Education loan').last);
      expect(find.text('Education loan'), findsWidgets);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Amount you owe now'),
        '150000',
      );
      await _tap(tester, find.widgetWithText(FilledButton, 'Add account'));

      expect(
        app.accounts.any(
          (a) =>
              a.name == 'Education loan' &&
              a.icon == 'loan' &&
              a.openingPaise == -15000000,
        ),
        isTrue,
      );
    },
  );

  testWidgets(
    'an investment page adds a valuation and applies it to the account',
    (tester) async {
      kUseGoogleFonts = false;
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      app.addAccount(
        const LedgerAccount(
          id: 'mf-1',
          name: 'Nifty 50 Index',
          kind: AccountKind.asset,
          ownerId: 'me',
          openingPaise: 10000000,
          icon: 'invest',
          bankDetails: BankDetails(accountType: 'Mutual fund'),
        ),
      );
      app.addAccount(
        const LedgerAccount(
          id: 'fd-1',
          name: 'SBI · FD',
          kind: AccountKind.asset,
          ownerId: 'me',
          openingPaise: 5000000,
          icon: 'fd',
          bankDetails: BankDetails(bankName: 'State Bank of India'),
        ),
      );

      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: const AccountDetailScreen(
              accountId: 'fd-1',
              workspaceId: 'me',
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      Future<void> scrollTo(Finder target) => tester.scrollUntilVisible(
        target,
        200,
        scrollable: find.byType(Scrollable).first,
      );
      await scrollTo(find.text('Add a valuation'));
      await _tap(tester, find.text('Add a valuation'));
      expect(find.byType(PlanEditor), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Name'),
        'SBI FD valuation',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Current value'),
        '54000',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Total contributed'),
        '50000',
      );
      await _tap(tester, find.widgetWithText(FilledButton, 'Save'));

      final apply = find.widgetWithText(
        TextButton,
        'Apply valuation to account',
      );
      await scrollTo(apply);
      await _tap(tester, apply);
      final fd = app.accounts.firstWhere((a) => a.id == 'fd-1');
      expect(accountBalance(fd, app.transactions), 5400000);
    },
  );

  testWidgets('a card page adds a statement for that card', (tester) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(
      const LedgerAccount(
        id: 'card-1',
        name: 'Amazon Pay ICICI',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'card',
      ),
    );

    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: const AccountDetailScreen(
            accountId: 'card-1',
            workspaceId: 'me',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await _tap(tester, find.text('Add a statement'));

    await tester.enterText(
      find.widgetWithText(TextFormField, 'Name'),
      'Amazon Pay statement',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Statement balance'),
      '8200',
    );
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));

    expect(app.items.single.destinationAccount, 'card-1');
    expect(app.items.single.amount, 820000);
    expect(find.text('Amazon Pay statement'), findsOneWidget);
  });

  testWidgets('entries saved before the move are all still reachable', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    PlannerItem item(String id, PlanType type, {bool done = false}) =>
        PlannerItem(
          id: id,
          workspace: 'me',
          type: type,
          title: id,
          amount: 500000,
          done: done,
        );
    for (final i in [
      item('Old car loan', PlanType.loan),
      item('Old bike loan', PlanType.loan, done: true),
      item('Old statement', PlanType.card),
      item('Old valuation', PlanType.investment),
    ]) {
      app.saveItem(i);
    }
    final saved = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(saved.dispose);
    Future<void> open(Widget page) async {
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        BookScope(
          controller: saved,
          child: MaterialApp(theme: buildTheme(), home: page),
        ),
      );
      await tester.pumpAndSettle();
    }

    Future<void> see(String text) async {
      await tester.scrollUntilVisible(
        find.text(text),
        120,
        scrollable: find
            .byWidgetPredicate(
              (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
            )
            .first,
      );
      expect(find.text(text), findsOneWidget);
    }

    await open(const DebtsScreen());
    await see('Old car loan');
    expect(find.text('Old bike loan'), findsNothing);
    await _tap(tester, find.text('Closed'));
    await see('Old bike loan');

    await open(const AccountsScreen());
    await see('Old statement');
    await _tap(tester, find.text('Investments'));
    await see('Old valuation');
  });

  testWidgets(
    'investments accept existing balance on create and allow editing it in Edit account',
    (tester) async {
      kUseGoogleFonts = false;
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: const AddAccountScreen(initialType: 'ppf'),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Existing balance (optional)'), findsOneWidget);
      expect(
        find.text(
          'Enter what you already hold for an existing investment, or leave empty for ₹0',
        ),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('add-account-balance')),
        '250000',
      );
      await _tap(tester, find.widgetWithText(FilledButton, 'Add account'));

      final ppf = app.accounts.singleWhere(
        (a) => a.name == 'Public Provident Fund (PPF)',
      );
      expect(ppf.openingPaise, 25000000);
      expect(accountBalance(ppf, app.transactions), 25000000);

      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: AccountDetailScreen(accountId: ppf.id, workspaceId: 'me'),
          ),
        ),
      );
      await tester.pumpAndSettle();
      // AccountDetailScreen header still omits quick Adjust balance for investments.
      expect(find.byTooltip('Adjust balance'), findsNothing);

      await _tap(tester, find.byTooltip('Edit account'));
      expect(find.byType(EditAccountScreen), findsOneWidget);
      expect(
        find.text('Existing / opening balance (optional)'),
        findsOneWidget,
      );

      await tester.enterText(
        find.byKey(const ValueKey('edit-opening-balance')),
        '325000.50',
      );
      await _tap(tester, find.text('Save'));

      final updated = app.accounts.singleWhere((a) => a.id == ppf.id);
      expect(updated.openingPaise, 32500050);
      expect(accountBalance(updated, app.transactions), 32500050);
    },
  );

  testWidgets(
    'plain SheetSelectField in DebtFormPage supports choosing an account and clearing to No account',
    (tester) async {
      kUseGoogleFonts = false;
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: const DebtFormPage(kind: DebtKind.lent),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await _tap(tester, find.byType(SheetSelectField<String?>));
      // Short list has no search field.
      expect(find.byKey(const ValueKey('sheet-select-search')), findsNothing);
      await _tap(tester, find.text('Cash').last);
      expect(
        tester
            .widget<SheetSelectField<String?>>(
              find.byType(SheetSelectField<String?>),
            )
            .initialValue,
        'cash',
      );

      // Reopen and explicitly pick "No account" (nullable value T = null).
      await _tap(tester, find.byType(SheetSelectField<String?>));
      await _tap(tester, find.text('No account').last);
      expect(
        tester
            .widget<SheetSelectField<String?>>(
              find.byType(SheetSelectField<String?>),
            )
            .initialValue,
        isNull,
      );
    },
  );
}
