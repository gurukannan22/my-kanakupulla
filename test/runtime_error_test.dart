import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/budget_editor/budget_editor.dart';
import 'package:finance_app/ui/screens/debts/debts_screen.dart';
import 'package:finance_app/ui/screens/plan_editor/plan_editor.dart';
import 'package:finance_app/ui/screens/planner/plan_presentation.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

Future<void> _page(WidgetTester tester, AppController app, Widget page) async {
  kUseGoogleFonts = false;
  addTearDown(app.dispose);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(theme: buildTheme(), home: page),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _vertical => find.byWidgetPredicate(
  (widget) =>
      widget is Scrollable && widget.axisDirection == AxisDirection.down,
);
AppController _book() => decodeBook(null, 'Synthetic');
PlannerItem _item(PlanType type, {String? attachment, int interval = 0}) =>
    PlannerItem(
      id: 'sample',
      workspace: 'me',
      type: type,
      title: 'Sample plan',
      amount: 12000,
      account: 'cash',
      date: DateTime(2026, 11, 15),
      interval: interval,
      attachment: attachment,
    );

void main() {
  testWidgets('a failed start opens the last signed-in book', (tester) async {
    kUseGoogleFonts = false;
    final book = _book();
    FlutterSecureStorage.setMockInitialValues({
      'kanakupulla.last_owner': '{"id":"owner","name":"Synthetic"}',
      'kanakupulla.private.v1.owner': encodeBook(book),
    });
    book.dispose();
    final widget = await openKanakupulla(
      initializeBackend: () async =>
          throw StateError('Synthetic startup failure'),
    );
    await tester.pumpWidget(widget);
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsOneWidget);
    expect(find.text('Continue with Google'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed start without a known book offers to try again', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    FlutterSecureStorage.setMockInitialValues({});
    var tries = 0;
    final widget = await openKanakupulla(
      initializeBackend: () async {
        tries++;
        throw StateError('Synthetic startup failure');
      },
    );
    await tester.pumpWidget(widget);
    await tester.pumpAndSettle();
    expect(find.text('Home'), findsNothing);
    await tester.tap(find.text('Try again'));
    await tester.pumpAndSettle();
    expect(tries, 2);
    expect(find.text('Try again'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'editing an account restored with an older icon does not render an error screen',
    (tester) async {
      final app = _book()
        ..addAccount(
          const LedgerAccount(
            id: 'sample',
            name: 'Old savings',
            kind: AccountKind.asset,
            ownerId: 'me',
            icon: 'savings-legacy',
          ),
        );
      await _page(
        tester,
        app,
        const AccountDetailScreen(accountId: 'sample', workspaceId: 'me'),
      );
      await tester.tap(find.byTooltip('Edit account'));
      await tester.pumpAndSettle();
      expect(find.text('Account name'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(app.accounts.last.icon, 'savings-legacy');
      await tester.tap(find.byTooltip('Edit account'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Account name'),
        'Unsaved',
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(app.accounts.last.name, 'Old savings');
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('editing a custom stored budget period keeps the current value', (
    tester,
  ) async {
    final app = _book();
    const old = Budget(
      id: 'sample',
      workspaceId: 'me',
      title: 'Sample budget',
      limitPaise: 120000,
      periodMonths: 6,
    );
    app.saveBudget(old);
    await _page(tester, app, const BudgetEditor(existing: old));
    expect(find.text('Edit budget'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(
      tester
          .widget<SheetSelectField<int>>(
            find.byKey(const ValueKey('budget-period')),
          )
          .initialValue,
      6,
    );
  });

  testWidgets('editing a custom stored bill interval does not fail', (
    tester,
  ) async {
    final app = _book();
    final item = _item(PlanType.bill, interval: 6);
    app.saveItem(item);
    await _page(tester, app, PlanEditor(PlanType.bill, existing: item));
    final interval = find.byKey(const ValueKey('bill-interval'));
    await tester.scrollUntilVisible(interval, 140, scrollable: _vertical.last);
    expect(tester.widget<SheetSelectField<int>>(interval).initialValue, 6);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'invalid restored receipt attachment leaves the editor available',
    (tester) async {
      final app = _book();
      final item = _item(PlanType.receipt, attachment: 'not encoded bytes!');
      app.saveItem(item);
      await _page(tester, app, PlanEditor(PlanType.receipt, existing: item));
      await tester.scrollUntilVisible(
        find.text('Receipt image unavailable. You can attach it again.'),
        140,
        scrollable: _vertical.last,
      );
      expect(
        find.text('Receipt image unavailable. You can attach it again.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('old imported transaction can open its transaction date picker', (
    tester,
  ) async {
    final app = _book();
    final record = LedgerTransaction(
      id: 'old',
      workspaceId: 'me',
      title: 'Old expense',
      date: DateTime(1899, 12, 31),
      kind: TransactionKind.expense,
      postings: const [Posting('cash', -2500), Posting('expense', 2500)],
    );
    app.addTransaction(record);
    await _page(tester, app, EntryFormScreen.saved(record));
    final calendarButton = find.text('31 Dec 1899');
    await tester.ensureVisible(calendarButton);
    await tester.pump();
    await tester.tap(calendarButton);
    await tester.pumpAndSettle();
    expect(find.byType(DatePickerDialog), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('save and cancel debt dialogs without using disposed fields', (
    tester,
  ) async {
    final app = _book();
    await _page(tester, app, const DebtsScreen());
    await tester.tap(find.byTooltip('Add a debt'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('No, skip'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Test partner');
    await tester.tap(find.byTooltip('Calculator'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('6'));
    await tester.tap(find.text('0').last);
    await tester.tap(find.text('Insert'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(app.debts.single.amountPaise, 6000);
    expect(app.debts.single.person, 'Test partner');
    await tester.tap(find.text('Record repayment'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, '20');
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    expect(app.debts.single.repaidPaise, 2000);
    await tester.tap(find.byTooltip('Add a debt'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(app.debts, hasLength(1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('offline options open and return without a widget exception', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = _book();
    addTearDown(app.dispose);
    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pumpAndSettle();
    final routes = <(String, String)>[
      ('Accounts', 'Accounts'),
      ('Budgets', 'Budgets'),
      ('Planned payments', 'Planned payments'),
      ('SMS review', 'Review bank messages'),
      ('Import statement', 'Review a statement'),
      ('Statistics', 'Statistics'),
      ('Lists', 'Lists'),
      ('Debts and loans', 'Debts and loans'),
      for (final e in planLabels.entries.where(
        (e) => !const [
          PlanType.bill,
          PlanType.shopping,
          PlanType.loan,
          PlanType.card,
          PlanType.investment,
        ].contains(e.key),
      ))
        (e.value, e.value),
    ];
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    for (final (option, heading) in routes) {
      final plan =
          option == 'Budgets' ||
          option == 'Lists' ||
          option == 'Debts and loans' ||
          planLabels.entries.any(
            (e) =>
                e.value == option &&
                e.key != PlanType.rule &&
                e.key != PlanType.template,
          );
      await tester.tap(
        find.widgetWithText(NavigationDestination, plan ? 'Plan' : 'More'),
      );
      await tester.pumpAndSettle();
      final row = find.text(option);
      if (row.evaluate().isEmpty) {
        await tester.scrollUntilVisible(row, 220, scrollable: vertical.last);
        await tester.pumpAndSettle();
      }
      await Scrollable.ensureVisible(tester.element(row), alignment: 0.5);
      await tester.pumpAndSettle();
      expect(row.hitTestable(), findsWidgets, reason: option);
      await tester.tap(row.hitTestable().first);
      await tester.pumpAndSettle();
      expect(find.text(heading), findsWidgets, reason: option);
      expect(tester.takeException(), isNull, reason: option);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });
}
