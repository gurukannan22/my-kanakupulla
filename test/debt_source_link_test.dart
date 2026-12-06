import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/screens/debt_form/debt_form_page.dart';
import 'package:finance_app/ui/screens/debt_record_picker/debt_record_picker.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction record(String id, String title) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: title,
  date: DateTime(2026, 11, 1),
  kind: TransactionKind.expense,
  category: 'Other',
  postings: const [Posting('cash', -100000), Posting('expense', 100000)],
);

void main() {
  test('valid record linking never posts money and survives restore', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final source = record('first', 'Debit');
    final deleted = record('removed', 'Deleted debit');
    app.addTransaction(source);
    app.addTransaction(deleted);
    app.revise(deleted, null);
    Debt debtFor(LedgerTransaction t, {String workspace = 'me'}) => Debt(
      id: 'rec-${t.id}',
      workspaceId: workspace,
      kind: DebtKind.lent,
      person: 'Original',
      amountPaise: t.amountPaise,
      date: t.date,
    );
    final revision = app.durableRevision;
    expect(app.addDebtFromRecord(debtFor(deleted), deleted), isFalse);
    expect(
      app.addDebtFromRecord(debtFor(source, workspace: 'together'), source),
      isFalse,
    );
    expect(app.durableRevision, revision);

    expect(app.addDebtFromRecord(debtFor(source), source), isTrue);
    expect(app.hasDebtForRecord(source), isTrue);
    expect(app.transactions.map((t) => t.id), ['first']);
    expect(accountBalance(app.accounts.single, app.transactions), -100000);

    final restored = decodeBook(encodeBook(app), 'Restored');
    addTearDown(restored.dispose);
    expect(restored.hasDebtForRecord(source), isTrue);
    expect(restored.addDebtFromRecord(debtFor(source), source), isFalse);
    expect(restored.recordsForDebt(restored.debts.single).single.id, 'first');
  });

  testWidgets('a stale form cannot replace a debt or erase its repayments', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final source = record('first', 'Already linked debit');
    app.addTransaction(source);
    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pumpAndSettle();
    final context = tester.element(find.byType(Scaffold).first);
    Navigator.of(context).push<void>(
      MaterialPageRoute(
        builder: (_) => DebtFormPage(kind: DebtKind.lent, record: source),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextField).first,
      'Attempted replacement',
    );

    app.addDebt(
      Debt(
        id: 'rec-first',
        workspaceId: 'me',
        kind: DebtKind.lent,
        person: 'Original',
        amountPaise: 100000,
        date: source.date,
      ),
    );
    expect(app.repayDebt(app.debts.single, 40000, accountId: 'cash'), isTrue);
    await tester.pumpAndSettle();
    final revision = app.durableRevision;
    final ledgerIds = app.transactions.map((t) => t.id).toList();
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();

    expect(app.debts.single.person, 'Original');
    expect(app.debts.single.remainingPaise, 60000);
    expect(app.recordsForDebt(app.debts.single), hasLength(2));
    expect(app.transactions.map((t) => t.id), ledgerIds);
    expect(app.durableRevision, revision);
    expect(
      find.text('This record is already linked to a debt.'),
      findsOneWidget,
    );
    expect(find.byType(DebtFormPage), findsOneWidget);
  });

  testWidgets('the picker disables a linked record even for a closed debt', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final source = record('first', 'Linked debit');
    final next = record('second', 'Other debit');
    app.addTransaction(source);
    app.addTransaction(next);
    app.addDebt(
      Debt(
        id: 'rec-first',
        workspaceId: 'me',
        kind: DebtKind.lent,
        person: 'Original',
        amountPaise: 100000,
        date: source.date,
        repaidPaise: 100000,
        closedDate: source.date,
        status: DebtStatus.repaid,
      ),
    );
    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pumpAndSettle();
    LedgerTransaction? picked;
    final context = tester.element(find.byType(Scaffold).first);
    Navigator.of(context)
        .push<LedgerTransaction>(
          MaterialPageRoute(builder: (_) => const DebtRecordPicker()),
        )
        .then((value) => picked = value);
    await tester.pumpAndSettle();

    await tester.tapAt(tester.getCenter(find.text('Linked debit')));
    await tester.pumpAndSettle();
    expect(find.byType(DebtRecordPicker), findsOneWidget);
    expect(find.text('Already linked to a debt'), findsOneWidget);
    expect(picked, isNull);
    await tester.tap(find.text('Other debit'));
    await tester.pumpAndSettle();
    expect(picked?.id, 'second');
    expect(app.debts.single.status, DebtStatus.repaid);
    expect(tester.takeException(), isNull);
  });
}
