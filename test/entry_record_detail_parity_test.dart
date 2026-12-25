import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/money.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/record_label_chip.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/common/segmented.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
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

      // Switching to Transfer swaps the choices under the amount.
      await tester.tap(find.text('Transfer'));
      await tester.pumpAndSettle();
      expect(find.text('From account'), findsOneWidget);
      expect(find.text('To account'), findsOneWidget);
      expect(find.text('Category'), findsNothing);

      await tester.tap(find.text('Expense'));
      await tester.pumpAndSettle();
      expect(find.text('Account'), findsOneWidget);
      await _tap(tester, find.text('Category'));
      await _tap(tester, find.text('Dining out').last);

      await tester.tap(find.byTooltip('More record details'));
      await tester.pumpAndSettle();
      for (final field in [
        'More details',
        'Currency',
        'Date',
        'Time',
        'Note',
        'Labels',
        'Status',
      ]) {
        expect(find.text(field), findsOneWidget, reason: field);
      }
      expect(find.text('Separate labels with commas'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'Lunch');
      await tester.pumpAndSettle();

      await _tap(tester, find.text('Add label'));
      await tester.enterText(find.byType(TextField).last, 'Work');
      await tester.tap(find.text('Add'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(RecordLabelChip, 'Work'), findsOneWidget);

      await _tap(tester, find.text('Status'));
      await _tap(tester, find.text('Uncleared'));

      await tester.tap(find.byTooltip('Save record'));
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

      await _mount(tester, app, EntryFormScreen.saved(target));

      expect(find.text('Details'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Duplicate record'),
        150,
        scrollable: _vertical.last,
      );
      expect(find.text('More details'), findsOneWidget);
      expect(find.text('Actions'), findsOneWidget);
      expect(find.text('Duplicate record'), findsOneWidget);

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

      // A label used before is offered as a one-tap chip.
      await _tap(tester, find.widgetWithText(ActionChip, 'Travel'));
      expect(find.widgetWithText(RecordLabelChip, 'Travel'), findsOneWidget);

      await tester.tap(find.byTooltip('Save record'));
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
      expect(find.text('Your share ₹200'), findsOneWidget);
      await _tap(tester, find.text('Paid by'));
      await _tap(tester, find.text('Partner').last);
      await tester.tap(find.byTooltip('More record details'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).first, 'Shared dinner');
      await tester.tap(find.byTooltip('Save record'));
      await tester.pumpAndSettle();

      final sharedTx = app.ledger
          .transactionsFor('together')
          .firstWhere((t) => t.title == 'Shared dinner');
      expect(sharedTx.split?.paidByMe, isFalse);

      await tester.pumpWidget(
        BookScope(
          controller: app,
          child: MaterialApp(
            theme: buildTheme(),
            home: EntryFormScreen.saved(sharedTx),
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.scrollUntilVisible(
        find.text('₹200'),
        150,
        scrollable: _vertical.last,
      );
      expect(find.text('Together'), findsOneWidget);
      expect(find.text('Shared with'), findsOneWidget);
      expect(find.text('50 / 50'), findsOneWidget);
      expect(find.text('₹200'), findsOneWidget);

      await _tap(
        tester,
        find.descendant(
          of: find.byType(Segmented<bool>),
          matching: find.text('You'),
        ),
      );
      await tester.tap(find.byTooltip('Save record'));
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
      await _tap(tester, find.byTooltip('More record details'));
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
        EntryFormScreen(entry: EntryKind.expense, accountId: first.id),
      );

      expect(find.text(first.name), findsOneWidget);
      expect(find.text(firstBalance), findsOneWidget);

      await tester.tap(find.text(first.name));
      await tester.pumpAndSettle();
      expect(find.text(firstBalance), findsWidgets);
      expect(find.text(secondBalance), findsOneWidget);

      await tester.tap(find.text(second.name).last);
      await tester.pumpAndSettle();
      expect(find.text(second.name), findsOneWidget);
      expect(find.text(secondBalance), findsOneWidget);

      app.toggleBalance();
      await tester.pumpAndSettle();
      expect(find.text(secondBalance), findsNothing);
      expect(find.text('₹ ••••'), findsWidgets);
    },
  );
}
