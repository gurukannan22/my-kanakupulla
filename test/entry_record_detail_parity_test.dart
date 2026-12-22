import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/money.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/record_label_chip.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/common/segmented.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/screens/record_editor/record_editor.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter_test/flutter_test.dart';

Future<void> _mount(
  WidgetTester tester,
  AppController app,
  Widget child, {
  Size size = const Size(390, 844),
  double textScale = 1.0,
}) async {
  kUseGoogleFonts = false;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(theme: buildTheme(), home: child),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _vertical => find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 150, scrollable: _vertical.last);
  }
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder.hitTestable().first);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets(
    'entry more details matches record detail fields and saves labels and status',
    (tester) async {
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      final beforeCount = app.transactions.length;

      await _mount(
        tester,
        app,
        const EntryFormScreen(entry: EntryKind.expense),
      );
      for (final key in ['1', '2', '0']) {
        await tester.tap(find.text(key).last);
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More transaction details'));
      await tester.pumpAndSettle();

      expect(find.text('DETAILS'), findsOneWidget);
      expect(find.text('MORE DETAILS'), findsOneWidget);
      expect(find.text('Category'), findsOneWidget);
      expect(find.text('Account'), findsOneWidget);
      expect(find.text('Amount (₹)'), findsOneWidget);
      expect(find.text('Currency'), findsOneWidget);
      expect(find.text('Date'), findsOneWidget);
      expect(find.text('Time'), findsOneWidget);
      expect(find.text('Note'), findsOneWidget);
      expect(find.text('Labels'), findsOneWidget);
      expect(find.text('Status'), findsOneWidget);
      expect(find.text('Separate labels with commas'), findsNothing);

      // Switching to Transfer inside More details updates fields consistently.
      await _tap(tester, find.text('Transfer'));
      expect(find.text('From account'), findsOneWidget);
      expect(find.text('To account'), findsOneWidget);
      expect(find.text('Category'), findsNothing);
      expect(find.text('Currency'), findsNothing);

      // Switch back to Expense and fill out fields.
      await _tap(tester, find.text('Expense'));
      await _tap(tester, find.text('Other'));
      await tester.enterText(find.byType(TextField).last, 'Dining out');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();

      await tester.enterText(find.byType(TextField).first, 'Lunch');
      await tester.pumpAndSettle();

      await _tap(tester, find.text('Add label'));
      await tester.enterText(find.byType(TextField).last, 'Work');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(RecordLabelChip, 'Work'), findsOneWidget);

      await _tap(tester, find.byType(SheetSelectField<RecordStatus>));
      await tester.tap(find.text('Uncleared').last);
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Save transaction'));
      await tester.pumpAndSettle();

      expect(app.transactions.length, beforeCount + 1);
      final saved = app.transactions.first;
      expect(saved.title, 'Lunch');
      expect(saved.category, 'Dining out');
      expect(saved.labels, ['Work']);
      expect(saved.status, RecordStatus.provisional);
      expect(saved.amountPaise, 12000);
    },
  );

  testWidgets(
    'record detail edits account, foreign currency, and suggested labels consistently',
    (tester) async {
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      final accounts = app.activeAccountsFor('me');
      expect(accounts.length, greaterThanOrEqualTo(2));
      final first = accounts[0];
      final second = accounts[1];

      app.addTransaction(
        LedgerTransaction(
          id: 'seed-label',
          workspaceId: 'me',
          title: 'Cab',
          date: DateTime(2026, 12, 8),
          kind: TransactionKind.expense,
          category: 'Transport',
          accountLabel: first.name,
          status: RecordStatus.verified,
          labels: const ['Travel'],
          postings: [Posting(first.id, -5000), const Posting('expense', 5000)],
        ),
      );
      final target = LedgerTransaction(
        id: 'edit-target',
        workspaceId: 'me',
        title: 'Coffee',
        date: DateTime(2026, 12, 9, 10, 30),
        kind: TransactionKind.expense,
        category: 'Dining out',
        accountLabel: first.name,
        status: RecordStatus.verified,
        postings: [Posting(first.id, -25000), const Posting('expense', 25000)],
      );
      app.addTransaction(target);

      await _mount(tester, app, RecordEditor(target));

      expect(find.text('DETAILS'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Duplicate transaction'),
        150,
        scrollable: _vertical.last,
      );
      expect(find.text('MORE DETAILS'), findsOneWidget);
      expect(find.text('ACTIONS'), findsOneWidget);
      expect(find.text('Duplicate transaction'), findsOneWidget);

      // Reassign account via shared bottom sheet.
      await _tap(tester, find.text(first.name).last);
      await tester.tap(find.text(second.name).last);
      await tester.pumpAndSettle();

      // Set foreign currency via shared currency dialog.
      await _tap(tester, find.text('INR'));
      await tester.tap(find.byType(SheetSelectField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('USD').last);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, '3.00');
      await tester.tap(find.text('Apply currency'));
      await tester.pumpAndSettle();
      expect(find.text('USD 3.00'), findsWidgets);

      // Add suggested label from existing records.
      await _tap(tester, find.text('Add label'));
      await _tap(tester, find.widgetWithText(ActionChip, 'Travel'));
      expect(find.widgetWithText(RecordLabelChip, 'Travel'), findsOneWidget);

      await tester.tap(find.byTooltip('Save transaction'));
      await tester.pumpAndSettle();

      final updated = app.transactions.firstWhere((t) => t.id == 'edit-target');
      expect(updated.accountLabel, second.name);
      expect(updated.postings.any((p) => p.accountId == second.id), isTrue);
      expect(updated.foreignAmount?.currency, ForeignCurrency.usd);
      expect(updated.foreignAmount?.minorUnits, 300);
      expect(updated.labels, ['Travel']);
    },
  );

  testWidgets(
    'together section stays consistent between entry more details and record detail',
    (tester) async {
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      app.generateCode();
      app.simulatePartnerJoined();

      await _mount(
        tester,
        app,
        Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: FilledButton(
                onPressed: () => openEntryForm(context, EntryKind.shared),
                child: const Text('Open entry'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('Open entry'));
      await tester.pumpAndSettle();

      for (final key in ['4', '0', '0']) {
        await tester.tap(find.text(key).last);
      }
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('More transaction details'));
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('₹200'),
        150,
        scrollable: _vertical.last,
      );
      expect(find.text('TOGETHER'), findsOneWidget);
      expect(find.text('Shared with Partner'), findsOneWidget);
      expect(find.text('50 / 50'), findsOneWidget);
      expect(find.text('₹200'), findsOneWidget);

      await _tap(
        tester,
        find.descendant(
          of: find.byType(Segmented<bool>),
          matching: find.text('Partner'),
        ),
      );
      await tester.scrollUntilVisible(
        find.byType(TextField).first,
        -150,
        scrollable: _vertical.last,
      );
      await tester.enterText(find.byType(TextField).first, 'Shared dinner');
      await tester.tap(find.byTooltip('Save transaction'));
      await tester.pumpAndSettle();

      final sharedTx = app.ledger
          .transactionsFor('together')
          .firstWhere((t) => t.title == 'Shared dinner');
      expect(sharedTx.split?.paidByMe, isFalse);

      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(theme: buildTheme(), home: RecordEditor(sharedTx)),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('₹200'),
        150,
        scrollable: _vertical.last,
      );
      expect(find.text('TOGETHER'), findsOneWidget);
      expect(find.text('Shared with Partner'), findsOneWidget);
      expect(find.text('50 / 50'), findsOneWidget);
      expect(find.text('₹200'), findsOneWidget);

      await _tap(
        tester,
        find.descendant(
          of: find.byType(Segmented<bool>),
          matching: find.text('You'),
        ),
      );
      await tester.tap(find.byTooltip('Save transaction'));
      await tester.pumpAndSettle();

      final editedShared = app.ledger
          .transactionsFor('together')
          .firstWhere((t) => t.id == sharedTx.id);
      expect(editedShared.split?.paidByMe, isTrue);
    },
  );

  testWidgets(
    'entry more details handles narrow phone and 200% text scale without overflow',
    (tester) async {
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      app.generateCode();
      app.simulatePartnerJoined();

      await _mount(
        tester,
        app,
        const EntryFormScreen(entry: EntryKind.shared),
        size: const Size(320, 640),
        textScale: 2.0,
      );
      await tester.tap(find.byTooltip('More transaction details'));
      await tester.pumpAndSettle();
      for (var i = 0; i < 10; i++) {
        await tester.drag(_vertical.last, const Offset(0, -250));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'entry form and account picker display current account balances and respect privacy mode',
    (tester) async {
      final app = AppController(repo: DemoRepository());
      addTearDown(app.dispose);
      final accounts = app.activeAccountsFor('me');
      final first = accounts[0];
      final second = accounts[1];
      final firstBalance = money(accountBalance(first, app.transactions));
      final secondBalance = money(accountBalance(second, app.transactions));

      await _mount(
        tester,
        app,
        const EntryFormScreen(entry: EntryKind.expense),
      );

      expect(find.text('New expense'), findsWidgets);
      expect(find.text(first.name.toUpperCase()), findsOneWidget);
      expect(find.text(firstBalance), findsOneWidget);

      await tester.tap(find.text(first.name.toUpperCase()));
      await tester.pumpAndSettle();
      expect(find.text(firstBalance), findsWidgets);
      expect(find.text(secondBalance), findsOneWidget);

      await tester.tap(find.text(second.name).last);
      await tester.pumpAndSettle();
      expect(find.text(second.name.toUpperCase()), findsOneWidget);
      expect(find.text(secondBalance), findsOneWidget);

      await tester.tap(find.byTooltip('More transaction details'));
      await tester.pumpAndSettle();
      expect(find.text(secondBalance), findsOneWidget);

      app.toggleBalance();
      await tester.pumpAndSettle();
      expect(find.text(secondBalance), findsNothing);
      expect(find.text('₹ ••••'), findsWidgets);
    },
  );
}
