import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/screens/debt_records/debt_records_page.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.tap(target);
  await tester.pumpAndSettle();
}

void main() {
  test('repayment eligibility and backdated full settlement', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    for (final icon in ['fd', 'rd', 'invest', 'card', 'loan']) {
      app.addAccount(
        LedgerAccount(
          id: icon,
          name: icon,
          ownerId: 'me',
          kind: ['card', 'loan'].contains(icon)
              ? AccountKind.liability
              : AccountKind.asset,
          icon: icon,
        ),
      );
    }
    final now = DateTime.now();
    final paidOn = DateTime(now.year, now.month, now.day - 2);
    for (final kind in DebtKind.values) {
      final debt = Debt(
        id: kind.name,
        workspaceId: 'me',
        kind: kind,
        person: 'Sample',
        date: paidOn,
        amountPaise: 100,
      );
      app.addDebt(debt);
      expect(
        app.repaymentAccounts(debt).map((a) => a.id),
        unorderedEquals(['cash', if (kind == DebtKind.borrowed) 'card']),
      );
      expect(app.repayDebt(debt, 100, accountId: 'fd'), isFalse);
      expect(
        app.repayDebt(debt, 100, paidOn: now.add(const Duration(days: 2))),
        isFalse,
      );
      expect(
        app.repayDebt(debt, 100, accountId: 'cash', paidOn: paidOn),
        isTrue,
      );
      expect(app.debts.firstWhere((d) => d.id == debt.id).closedDate, paidOn);
      expect(app.transactions.every((t) => t.date == paidOn), isTrue);
    }
  });

  test('moving the closing repayment moves the debt closing date', () {
    final today = DateUtils.dateOnly(DateTime.now());
    DateTime ago(int days) =>
        DateTime(today.year, today.month, today.day - days);
    for (final kind in DebtKind.values) {
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      app.addDebt(
        Debt(
          id: 'debt',
          workspaceId: 'me',
          kind: kind,
          person: 'Sample',
          date: ago(9),
          amountPaise: 300,
        ),
      );
      Debt debt() => app.debts.single;
      LedgerTransaction paid(int amount) =>
          app.transactions.singleWhere((t) => t.amountPaise == amount);
      app.repayDebt(debt(), 100, accountId: 'cash', paidOn: ago(5));
      app.repayDebt(debt(), 200, accountId: 'cash', paidOn: ago(2));

      app.revise(paid(200), paid(200).revised(date: ago(3)));
      expect(debt().closedDate, ago(3));
      app.revise(paid(100), paid(100).revised(date: ago(6)));
      expect(debt().closedDate, ago(3));
      app.revise(paid(200), paid(200).revised(date: ago(8)));
      expect(debt().closedDate, ago(6));
      expect(debt().repaidPaise, 300);
      expect(debt().status, DebtStatus.repaid);
    }
  });

  for (final bound in [false, true]) {
    testWidgets(
      bound
          ? 'a repayment offers the debt’s known active account'
          : 'an unlinked debt never sends a repayment to an arbitrary account',
      (tester) async {
        kUseGoogleFonts = false;
        tester.view.physicalSize = const Size(320, 680);
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        final app = decodeBook(null, 'Fixture');
        addTearDown(app.dispose);
        const bank = LedgerAccount(
          id: 'bank',
          name: 'Sample Bank',
          kind: AccountKind.asset,
          ownerId: 'me',
        );
        app.addAccount(bank);
        final debt = Debt(
          id: 'loan',
          workspaceId: 'me',
          kind: DebtKind.lent,
          person: 'Sample person',
          date: DateTime(2026, 11, 1),
          amountPaise: 100000,
          accountId: bound ? bank.id : null,
        );
        app.addDebt(debt);
        await tester.pumpWidget(
          BookScope(
            controller: app,
            child: const MaterialApp(home: DebtRecordsPage(debtId: 'loan')),
          ),
        );
        await tester.pumpAndSettle();
        Future<void> open() async {
          await tap(tester, find.byTooltip('More options'));
          await tap(tester, find.text('Record repayment'));
        }

        final checkbox = find.widgetWithText(
          CheckboxListTile,
          'Update account balance',
        );
        final account = find.byType(SheetSelectField<String>);
        final submit = find.text('Record');
        await open();
        expect(tester.widget<CheckboxListTile>(checkbox).value, bound);

        if (!bound) {
          expect(account, findsNothing);
          await tester.enterText(find.byType(TextFormField), '100');
          await tap(tester, submit);
          expect(app.debts.single.remainingPaise, 90000);
          expect(app.transactions, isEmpty);
          await open();
          await tap(tester, checkbox);
          expect(
            tester.widget<SheetSelectField<String>>(account).initialValue,
            isNull,
          );
          await tap(tester, submit);
          expect(find.text('Choose an active account'), findsOneWidget);
          expect(app.debts.single.remainingPaise, 90000);
          expect(app.transactions, isEmpty);
          await tap(tester, account);
          await tap(tester, find.text('Sample Bank').hitTestable().last);
        }

        expect(
          tester.widget<SheetSelectField<String>>(account).initialValue,
          bank.id,
        );
        await tap(tester, submit);
        expect(app.transactions.single.postings.map((p) => p.accountId), [
          'bank',
          'equity',
        ]);
        expect(app.debts.single.remainingPaise, 0);
        expect(accountBalance(bank, app.transactions), bound ? 100000 : 90000);
        final cash = app.accounts.firstWhere((a) => a.id == 'cash');
        expect(accountBalance(cash, app.transactions), 0);
        expect(tester.takeException(), isNull);
      },
    );
  }
}
