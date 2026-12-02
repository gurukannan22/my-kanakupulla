import 'package:finance_app/app_state.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/screens/account_detail.dart';
import 'package:finance_app/ui/screens/budgets.dart';
import 'package:finance_app/ui/screens/debts.dart';
import 'package:finance_app/ui/screens/planner.dart';
import 'package:finance_app/ui/screens/record_editor.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

Future<void> _page(WidgetTester tester, AppController app, Widget page) async {
  kUseGoogleFonts = false;
  addTearDown(app.dispose);
  await tester.pumpWidget(
    AppScope(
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
  testWidgets('backend initialization failure opens the real offline shell', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    FlutterSecureStorage.setMockInitialValues({});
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
      await tester.enterText(find.byType(TextFormField), 'Unsaved');
      await tester.tap(find.text('Cancel'));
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
          .widget<DropdownButtonFormField<int>>(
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
    expect(
      tester.widget<DropdownButtonFormField<int>>(interval).initialValue,
      6,
    );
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
    await _page(tester, app, RecordEditor(record));
    final calendarButton = find.byIcon(Icons.calendar_today_outlined);
    await tester.ensureVisible(calendarButton);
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
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I Lent'));
    await tester.pumpAndSettle();
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('flutter_contacts'),
      (call) async => call.method == 'permissions.request' ? 'denied' : null,
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_contacts'),
        null,
      ),
    );
    await tester.tap(find.text('No, skip'));
    await tester.pumpAndSettle();
    expect(
      find.text('Contacts access is off. Type the name instead.'),
      findsOneWidget,
    );
    await tester.enterText(find.byType(TextField).first, 'Test partner');
    await tester.tap(find.text('Amount in INR'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('6'));
    await tester.tap(find.text('0').last);
    await tester.tap(find.text('Insert'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Save'));
    await tester.pumpAndSettle();
    expect(app.debts.single.amountPaise, 6000);
    expect(app.debts.single.person, 'Test partner');
    await tester.tap(find.text('Record repayment'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, '20');
    await tester.tap(find.text('Record'));
    await tester.pumpAndSettle();
    expect(app.debts.single.repaidPaise, 2000);
    await tester.tap(find.byType(FloatingActionButton));
    await tester.pumpAndSettle();
    await tester.tap(find.text('I Borrowed'));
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

    final routes = <(String, String)>[
      ('Accounts', 'Accounts'),
      ('Budgets', 'Budgets'),
      ('Bills & subscriptions', 'Bills & subscriptions'),
      ('SMS review', 'Review bank messages'),
      ('Import bank statement', 'Review a statement'),
      ('Reports', 'Monthly cash flow'),
      for (final e in planLabels.entries.where((e) => e.key != PlanType.bill))
        (e.value, e.value),
    ];
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    for (final (option, heading) in routes) {
      final row = find.text(option);
      if (row.evaluate().isEmpty) {
        await tester.scrollUntilVisible(row, 220, scrollable: vertical.last);
        await tester.pumpAndSettle();
      }
      await tester.ensureVisible(row);
      await tester.tap(row.hitTestable().first);
      await tester.pumpAndSettle();
      expect(find.text(heading), findsWidgets, reason: option);
      expect(tester.takeException(), isNull, reason: option);
      await tester.pageBack();
      await tester.pumpAndSettle();
    }
  });
}
