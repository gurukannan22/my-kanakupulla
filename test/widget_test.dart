import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/main.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/account_type_field.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/tx_row.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:finance_app/ui/common/chip_row.dart';
import 'package:finance_app/ui/common/segmented.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

Future<void> _start(WidgetTester tester) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = const Size(1170, 2532);
  tester.view.devicePixelRatio = 3;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    FinanceApp(controller: AppController(repo: DemoRepository())),
  );
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String label) async {
  await tester.tap(find.byTooltip('Open menu'));
  await tester.pumpAndSettle();
  await tester.tap(
    find.descendant(of: find.byType(Drawer), matching: find.text(label)),
  );
  await tester.pumpAndSettle();
}

Future<void> _tapText(WidgetTester tester, String text) async {
  final f = find.text(text).first;
  if (find.text(text).evaluate().isEmpty) {
    // Lists build lazily: scroll the visible vertical list until it appears.
    await tester.scrollUntilVisible(
      find.text(text),
      250,
      scrollable: find
          .byWidgetPredicate(
            (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
          )
          .last,
    );
  }
  await tester.ensureVisible(f);
  await tester.pumpAndSettle();
  await tester.tap(f);
  await tester.pumpAndSettle();
}

Finder get _workspaceSwitch => find.byType(Segmented<String>);

void main() {
  testWidgets('personal by default: no Together switch until paired', (
    tester,
  ) async {
    await _start(tester);
    expect(find.text('Budgets & Goals'), findsWidgets);
    expect(_workspaceSwitch, findsNothing);
    await _tab(tester, 'Records');
    expect(_workspaceSwitch, findsNothing);
    expect(find.text('Weekly groceries'), findsNothing);
  });

  testWidgets(
    'expense entry supports save, edit, cancelled delete and delete',
    (tester) async {
      await _start(tester);
      await tester.tap(find.byTooltip('Add transaction'));
      await tester.pumpAndSettle();
      expect(find.text('Transfer'), findsOneWidget);
      expect(find.text('Templates'), findsOneWidget);
      await _tapText(tester, 'New record');
      expect(find.bySemanticsLabel('New expense'), findsOneWidget);
      await tester.tap(find.byTooltip('Save transaction'));
      await tester.pumpAndSettle();
      expect(find.text('Enter an amount greater than zero'), findsOneWidget);
      for (final key in ['4', '0', '+', '2', '.', '5', '=']) {
        await _tapText(tester, key);
      }
      await tester.tap(find.byTooltip('More transaction details'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Tea');
      await tester.tap(find.byTooltip('Save transaction'));
      await tester.pumpAndSettle();
      await _tab(tester, 'Records');
      expect(find.text('"Tea"'), findsOneWidget);
      expect(find.text('−₹42.50'), findsOneWidget);

      await _tapText(tester, '"Tea"');
      expect(find.text('Record detail'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Note'),
        'Tea and toast',
      );
      await tester.tap(find.byTooltip('Save transaction'));
      await tester.pumpAndSettle();
      expect(find.text('"Tea and toast"'), findsOneWidget);

      await _tapText(tester, '"Tea and toast"');
      await tester.tap(find.byTooltip('Delete transaction'));
      await tester.pumpAndSettle();
      await _tapText(tester, 'Cancel');
      expect(find.text('Record detail'), findsOneWidget);
      await tester.tap(find.byTooltip('Delete transaction'));
      await tester.pumpAndSettle();
      await _tapText(tester, 'Delete');
      expect(find.text('"Tea and toast"'), findsNothing);
    },
  );

  testWidgets('a calculator template loads a draft before saving', (
    tester,
  ) async {
    await _start(tester);
    final app = ProviderScope.containerOf(
      tester.element(find.byType(Scaffold).first),
      listen: false,
    ).read(bookControllerProvider);
    final before = app.transactions.length;
    final account = app.activeAccounts.first;
    app.saveItem(
      PlannerItem(
        id: 'template-test',
        title: 'Template test expense',
        workspace: 'me',
        type: PlanType.template,
        account: account.id,
        amount: 4300,
        note: 'Food',
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await _tapText(tester, 'Template: Template test expense');
    expect(find.bySemanticsLabel(RegExp(r'^−₹43(?:\.00)?$')), findsOneWidget);
    expect(app.transactions.length, before);
    await tester.tap(find.byTooltip('Save transaction'));
    await tester.pumpAndSettle();
    expect(app.transactions.length, before + 1);
    expect(
      app.transactions.any((record) => record.title == 'Template test expense'),
      isTrue,
    );
  });

  testWidgets(
    'calculator currency is optional and uses INR for ledger postings',
    (tester) async {
      await _start(tester);
      final app = ProviderScope.containerOf(
        tester.element(find.byType(Scaffold).first),
        listen: false,
      ).read(bookControllerProvider);
      await tester.tap(find.byTooltip('Add transaction'));
      await tester.pumpAndSettle();
      await _tapText(tester, 'New record');
      await tester.tap(find.byTooltip('Choose currency'));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await _tapText(tester, 'USD');
      await _tapText(tester, 'Apply currency');
      expect(find.text('Enter a valid amount'), findsOneWidget);
      await tester.enterText(find.byType(TextFormField).last, '2.50');
      await _tapText(tester, 'Apply currency');
      expect(find.text('USD 2.50'), findsOneWidget);
      await _tapText(tester, 'USD 2.50');
      await _tapText(tester, 'Cancel');
      expect(find.text('USD 2.50'), findsOneWidget);
      for (final key in ['2', '1', '0']) {
        await _tapText(tester, key);
      }
      await tester.tap(find.byTooltip('Save transaction'));
      await tester.pumpAndSettle();
      expect(app.transactions.first.amountPaise, 21000);
      expect(app.transactions.first.foreignAmount?.display, 'USD 2.50');
    },
  );

  testWidgets('add an account, then spend from it', (tester) async {
    await _start(tester);
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await _tapText(tester, 'More add options');
    await tester.tap(find.text('Add account').hitTestable().last);
    await tester.pumpAndSettle();
    expect(find.text('Add an account.'), findsOneWidget);
    await tester.tap(find.byType(AccountTypeField));
    await tester.pumpAndSettle();
    await _tapText(tester, 'Cash');
    await tester.enterText(find.byType(TextFormField).at(0), 'Wallet');
    await tester.enterText(find.byType(TextFormField).at(1), '1,000');
    await tester.tap(find.text('Add account').last);
    await tester.pumpAndSettle();
    expect(find.text('Wallet added.'), findsOneWidget);

    // Spend ₹250 from the new account.
    await tester.tap(find.byTooltip('Add transaction'));
    await tester.pumpAndSettle();
    await _tapText(tester, 'New record');
    expect(find.text('Wallet added.'), findsNothing);
    for (final key in ['2', '5', '0']) {
      await _tapText(tester, key);
    }
    await tester.tap(find.text('SALARY ACCOUNT'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Wallet').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('More transaction details'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).first, 'Snacks');
    await tester.tap(find.byTooltip('Save transaction'));
    await tester.pumpAndSettle();

    await _tab(tester, 'Accounts');
    expect(find.text('Wallet'), findsOneWidget);
    expect(find.text('₹750'), findsOneWidget);
    expect(find.text('Add account'), findsOneWidget);
  });

  testWidgets('create a goal from the Goals tab', (tester) async {
    await _start(tester);
    await _tab(tester, 'Goals');
    await tester.tap(find.byTooltip('Add goal'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Create goal'));
    await tester.pumpAndSettle();
    expect(find.text('Give the goal a name'), findsOneWidget);
    expect(find.text('Enter a target like 50000'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).at(0), 'New bike');
    await tester.enterText(find.byType(TextFormField).at(1), '80000');
    await tester.enterText(find.byType(TextFormField).at(2), '20000');
    await tester.tap(find.text('Create goal'));
    await tester.pumpAndSettle();
    expect(find.text('Goal "New bike" created.'), findsOneWidget);
    await _tapText(tester, 'New bike');
    expect(find.text('New bike'), findsOneWidget);
  });

  testWidgets('search narrows activity', (tester) async {
    await _start(tester);
    await _tab(tester, 'Records');
    expect(find.text('Groceries'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, 'salary');
    await tester.pumpAndSettle();
    expect(find.text('Groceries'), findsNothing);
    expect(find.text('Salary'), findsWidgets);
    await tester.enterText(find.byType(TextField).first, 'zzz');
    await tester.pumpAndSettle();
    expect(find.text('No matching transactions'), findsOneWidget);
  });

  testWidgets('pairing opens Together; either person can leave', (
    tester,
  ) async {
    final privateGroceries = find.byWidgetPredicate(
      (widget) => widget is TxRow && widget.t.title == 'Groceries',
    );
    await _start(tester);
    await _tab(tester, 'Group sharing');
    await _tapText(tester, 'Generate a code');
    expect(find.text('Share this code.'), findsOneWidget);
    await _tapText(tester, 'Simulate partner joining (demo)');
    expect(find.text('Linked with Partner.'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();

    await _tab(tester, 'Home');
    expect(_workspaceSwitch, findsOneWidget);
    await tester.tap(
      find.descendant(of: _workspaceSwitch, matching: find.text('Together')),
    );
    await tester.pumpAndSettle();
    expect(
      ProviderScope.containerOf(
        tester.element(_workspaceSwitch),
        listen: false,
      ).read(bookControllerProvider).together,
      isTrue,
    );
    await _tab(tester, 'Records');
    expect(find.text('"Weekly groceries"'), findsOneWidget);
    expect(privateGroceries, findsNothing);

    await _tab(tester, 'Group sharing');
    await _tapText(tester, 'Leave couple mode');
    await tester.tap(find.text('Leave'));
    await tester.pumpAndSettle();
    expect(find.text('Link with a partner'), findsOneWidget);
    await tester.pageBack();
    await tester.pumpAndSettle();
    await _tab(tester, 'Records');
    expect(_workspaceSwitch, findsNothing);
    expect(find.text('Weekly groceries'), findsNothing);
    expect(privateGroceries, findsOneWidget);
  });

  testWidgets('entering a partner code validates, then links', (tester) async {
    await _start(tester);
    await _tab(tester, 'Group sharing');
    await _tapText(tester, "Enter partner's code");
    await tester.enterText(find.byType(TextField).last, 'abc');
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.textContaining('Codes are 6 letters'), findsOneWidget);
    await tester.enterText(find.byType(TextField).last, 'KQ7-M2P');
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.text('Linked with Partner.'), findsOneWidget);
  });

  testWidgets('goal filters', (tester) async {
    await _start(tester);
    await _tab(tester, 'Goals');
    expect(find.text('Active'), findsOneWidget);
    // Personal goal badges may be visible; the workspace filter is link-only.
    expect(
      find.descendant(
        of: find.byType(ChipRow),
        matching: find.text('Personal'),
      ),
      findsNothing,
    );
    await _tapText(tester, 'Reached');
    expect(find.text('New laptop'), findsOneWidget);
    expect(find.text('Emergency fund'), findsNothing);
  });

  testWidgets('statement review is clearly a preview', (tester) async {
    await _start(tester);
    await _tab(tester, 'Others');
    await _tapText(tester, 'Import bank statement');
    expect(find.text('Preview only'), findsOneWidget);
    expect(find.text('₹2,399'), findsOneWidget);
  });
}
