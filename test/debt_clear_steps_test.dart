import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/screens/debt_form/debt_form_page.dart';
import 'package:finance_app/ui/screens/debt_records/debt_records_page.dart';
import 'package:finance_app/ui/screens/debts/debt_actions.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

AppController _book() {
  final repo = InMemoryLedger()
    ..addAccount(
      const LedgerAccount(
        id: 'cash',
        name: 'Cash',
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
      person: 'Asha',
      amountPaise: 50000,
      date: DateTime(2026, 8, 5),
      accountId: 'cash',
    ),
    postToAccount: true,
  );
  return app;
}

Future<void> _open(WidgetTester tester, AppController app, Widget page) async {
  tester.view.physicalSize = const Size(400, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute<void>(builder: (_) => page),
              ),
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

void main() {
  setUp(() => kUseGoogleFonts = false);

  testWidgets('deleting a debt says its record stays, and can be undone', (
    tester,
  ) async {
    final app = _book();
    late BuildContext page;
    await _open(
      tester,
      app,
      Scaffold(
        body: Builder(
          builder: (context) {
            page = context;
            return const SizedBox();
          },
        ),
      ),
    );
    final deleted = deleteDebtFlow(page, app, app.debts.single);
    await tester.pumpAndSettle();
    expect(find.text('Delete the debt with Asha?'), findsOneWidget);
    expect(find.textContaining('1 linked record stays'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(await deleted, isTrue);
    expect(app.debts, isEmpty);
    expect(app.transactions, hasLength(1));

    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.debts.single.person, 'Asha');
    expect(app.transactions, hasLength(1));
  });

  testWidgets('forgiving a debt can be undone', (tester) async {
    final app = _book();
    await _open(tester, app, DebtRecordsPage(debtId: app.debts.single.id));
    await tester.ensureVisible(find.text('Forgive'));
    await tester.tap(find.text('Forgive'));
    await tester.pumpAndSettle();
    expect(app.debts.single.isClosed, isTrue);
    expect(find.text('Forgiven. Asha owes you nothing now.'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.debts.single.isClosed, isFalse);
  });

  testWidgets('a lent record shows one account and keeps its balance', (
    tester,
  ) async {
    final app = _book();
    await _open(tester, app, EntryFormScreen.saved(app.transactions.single));
    expect(find.text('Paid from'), findsOneWidget);
    expect(find.text('To account'), findsNothing);
    expect(find.textContaining('Cash → Cash'), findsNothing);
  });

  testWidgets('the debt form explains itself and guards typed text', (
    tester,
  ) async {
    final app = _book();
    await _open(tester, app, const DebtFormPage(kind: DebtKind.lent));
    expect(find.byType(SheetSelectField<String?>), findsOneWidget);
    expect(find.byTooltip('Remove due date'), findsNothing);
    expect(
      find.text('Only the debt is saved. No account balance changes.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).first, 'Ravi');
    await tester.pump();
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
    await tester.tap(find.text('Keep editing'));
    await tester.pumpAndSettle();
    expect(find.text('Ravi'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    await tester.tap(find.text('Discard changes'));
    await tester.pumpAndSettle();
    expect(find.byType(DebtFormPage), findsNothing);
    expect(app.debts, hasLength(1));
  });

  test('due dates read as words near the day', () {
    Debt due(DateTime date) => Debt(
      id: 'x',
      workspaceId: 'me',
      kind: DebtKind.borrowed,
      person: 'Asha',
      amountPaise: 100,
      date: DateTime(2026),
      dueDate: date,
    );
    final now = DateTime(2026, 8, 5, 18);
    expect(debtDue(due(DateTime(2026, 8, 5)), now)!.text, 'Due today');
    expect(debtDue(due(DateTime(2026, 8, 5)), now)!.overdue, isFalse);
    expect(debtDue(due(DateTime(2026, 8, 6)), now)!.text, 'Due tomorrow');
    expect(
      debtDue(due(DateTime(2026, 8, 1)), now)!.text,
      'Overdue since 1 Aug 2026',
    );
  });
}
