import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/record_form.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/screens/lists/lists_screen.dart';
import 'package:finance_app/ui/shell/start_coordinator.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

AppController _book() {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  for (final id in ['bank', 'card']) {
    app.addAccount(
      LedgerAccount(
        id: id,
        name: 'My $id',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'bank',
      ),
    );
  }
  return app;
}

LedgerTransaction _record(
  String id,
  TransactionKind kind,
  String from, {
  String? to,
  DateTime? date,
  String? refundOf,
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: id,
  date: date ?? DateTime(2025, 2, 1),
  kind: kind,
  category: 'Other',
  accountLabel: from,
  status: RecordStatus.verified,
  refundOf: refundOf,
  postings: recordPostings(kind, 100, from: from, to: to),
);

Future<void> _mount(
  WidgetTester tester,
  AppController app, {
  Size size = const Size(400, 860),
  double text = 1,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(
        theme: buildTheme(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context)
              .copyWith(textScaler: TextScaler.linear(text)),
          child: child!,
        ),
        home: StartCoordinator(
          child: Builder(
            builder: (context) => Scaffold(
              body: TextButton(
                onPressed: () => openEntryForm(context, EntryKind.expense),
                child: const Text('Open'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => kUseGoogleFonts = false);
  final now = DateTime.now();

  test('the last account of the same type is the usual one', () {
    final records = [
      _record(
        'ahead',
        TransactionKind.expense,
        'cash',
        date: DateTime(2025, 4),
      ),
      _record('refund', TransactionKind.expense, 'cash', refundOf: 'x'),
      _record('closed', TransactionKind.expense, 'old'),
      _record('salary', TransactionKind.income, 'bank'),
      _record('shop', TransactionKind.expense, 'card'),
      _record('move', TransactionKind.transfer, 'bank', to: 'cash'),
    ];
    ({String? from, String? to}) usual(TransactionKind kind) => usualAccounts(
      kind,
      records,
      usable: {'cash', 'bank', 'card'},
      now: DateTime(2025, 3),
    );
    expect(usual(TransactionKind.expense), (from: 'card', to: null));
    expect(usual(TransactionKind.income), (from: 'bank', to: null));
    expect(usual(TransactionKind.transfer), (from: 'bank', to: 'cash'));
    expect(usual(TransactionKind.repayment), (from: null, to: null));
  });

  testWidgets('a new record starts with the usual account', (tester) async {
    final app = _book()
      ..addTransaction(_record('shop', TransactionKind.expense, 'card'))
      ..addTransaction(_record('pay', TransactionKind.income, 'bank'));
    await _mount(tester, app);
    await _tap(tester, find.text('Open'));
    expect(find.text('My card'), findsOneWidget);
    await _tap(tester, find.text('Income'));
    expect(find.text('My bank'), findsOneWidget);
  });

  testWidgets('a saved record can be taken back or opened', (tester) async {
    final app = _book();
    await _mount(tester, app);
    await _tap(tester, find.text('Open'));
    await _tap(tester, find.text('7').last);
    await _tap(tester, find.text('Save record'));
    expect(app.transactions, hasLength(1));
    await _tap(tester, find.text('Undo'));
    expect(app.transactions, isEmpty);
    expect(find.text('Record saved'), findsNothing);
    expect(find.text('Record deleted'), findsOneWidget);
    expect(find.byIcon(Icons.error_outline_rounded), findsNothing);
    expect(
      tester.widget<SnackBar>(find.byType(SnackBar)).duration,
      const Duration(seconds: 6),
    );

    await _tap(tester, find.text('Open'));
    await _tap(tester, find.text('7').last);
    await _tap(tester, find.text('Save record'));
    await _tap(tester, find.text('View'));
    expect(find.text('Record detail'), findsOneWidget);
  });

  testWidgets('a category rule applied during save still allows Undo', (
    tester,
  ) async {
    final app = _book()
      ..saveItem(
        const PlannerItem(
          id: 'rule',
          workspace: 'me',
          type: PlanType.rule,
          title: 'Expense',
          note: 'Dining out',
        ),
      );
    await _mount(tester, app);
    await _tap(tester, find.text('Open'));
    await _tap(tester, find.text('7').last);
    await _tap(tester, find.text('Save record'));
    expect(app.transactions.single.category, 'Dining out');
    await _tap(tester, find.text('Undo'));
    expect(app.transactions, isEmpty);
    expect(find.text('Record deleted'), findsOneWidget);
  });

  testWidgets('a hand-picked category survives a matching category rule', (
    tester,
  ) async {
    final app = _book()
      ..saveItem(
        const PlannerItem(
          id: 'rule',
          workspace: 'me',
          type: PlanType.rule,
          title: 'Groceries',
          note: 'Dining out',
        ),
      );
    await _mount(tester, app);
    await _tap(tester, find.text('Open'));
    await _tap(tester, find.text('7').last);
    await _tap(tester, find.text('Choose'));
    await _tap(tester, find.text('Groceries').last);
    await _tap(tester, find.text('Save record'));
    expect(app.transactions.single.category, 'Groceries');
  });

  for (final save in ['Save record', 'Add another']) {
    testWidgets('$save Undo explains an edit and opens the changed record', (
      tester,
    ) async {
      final app = _book();
      await _mount(tester, app, size: const Size(360, 860), text: 2);
      await _tap(tester, find.text('Open'));
      await _tap(tester, find.text('7').last);
      await _tap(tester, find.text(save));
      final saved = app.transactions.single;
      app.revise(saved, saved.revised(title: 'Changed'));
      await _tap(tester, find.text('Undo'));
      expect(app.transactions.single.title, 'Changed');

      final message = find.text("Couldn't undo. The record has changed.");
      expect(message, findsOneWidget);
      final snack = tester.widget<SnackBar>(find.byType(SnackBar));
      expect(snack.backgroundColor, isNull);
      expect(snack.duration, greaterThan(const Duration(seconds: 6)));
      final icon = tester.widget<Icon>(
        find.descendant(
          of: find.byType(SnackBar),
          matching: find.byIcon(Icons.error_outline_rounded),
        ),
      );
      final background = Theme.of(tester.element(message))
          .snackBarTheme
          .backgroundColor!;
      final contrast =
          (icon.color!.computeLuminance() + 0.05) /
          (background.computeLuminance() + 0.05);
      expect(contrast, greaterThanOrEqualTo(4.5));
      await tester.pump(const Duration(seconds: 7));
      expect(message, findsOneWidget);
      await _tap(tester, find.text('View'));
      expect(find.text('Record detail'), findsOneWidget);
      final titleField = tester.widget<TextField>(
        find.widgetWithText(TextField, 'Note'),
      );
      expect(titleField.controller!.text, 'Changed');
      expect(tester.takeException(), isNull);
    });

    testWidgets('$save Undo explains a blocked deletion with View', (
      tester,
    ) async {
      final app = _book();
      await _mount(tester, app);
      await _tap(tester, find.text('Open'));
      await _tap(tester, find.text('7').last);
      await _tap(tester, find.text(save));
      final saved = app.transactions.single;
      app.refund(saved, 100);
      await _tap(tester, find.text('Undo'));
      expect(app.transactions, contains(saved));
      expect(find.text("Couldn't undo"), findsOneWidget);
      expect(find.text('View'), findsOneWidget);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
      if (save == 'Add another') {
        expect(find.textContaining('₹7 saved'), findsOneWidget);
      }
    });

    testWidgets('$save Undo for an absent record has no View', (tester) async {
      final app = _book();
      await _mount(tester, app);
      await _tap(tester, find.text('Open'));
      await _tap(tester, find.text('7').last);
      await _tap(tester, find.text(save));
      app.deleteRecord(app.transactions.single);
      await _tap(tester, find.text('Undo'));
      expect(app.transactions, isEmpty);
      expect(find.text("Couldn't undo"), findsOneWidget);
      expect(find.textContaining('record has changed'), findsNothing);
      expect(find.text('View'), findsNothing);
      expect(find.textContaining('₹7 saved'), findsNothing);
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);
    });
  }

  testWidgets('add another keeps the date and account', (tester) async {
    final app = _book();
    await _mount(tester, app);
    await _tap(tester, find.text('Open'));
    await _tap(tester, find.byTooltip('Change to yesterday'));
    await _tap(tester, find.text('Cash'));
    await _tap(tester, find.text('My bank').last);
    await _tap(tester, find.text('7').last);
    await _tap(tester, find.text('Add another'));
    expect(find.textContaining('₹7 saved'), findsOneWidget);
    expect(find.text('My bank'), findsOneWidget);

    await _tap(tester, find.text('8').last);
    expect(find.textContaining('saved'), findsNothing);
    await _tap(tester, find.text('Save record'));
    expect(app.transactions.map((t) => t.amountPaise), {700, 800});
    for (final t in app.transactions) {
      expect(t.postings.first.accountId, 'bank');
      expect(
        DateUtils.dateOnly(t.date),
        DateTime(now.year, now.month, now.day - 1),
      );
    }
  });

  testWidgets('after add another, Undo works and closing asks nothing', (
    tester,
  ) async {
    final app = _book();
    await _mount(tester, app);
    await _tap(tester, find.text('Open'));
    await _tap(tester, find.text('7').last);
    await _tap(tester, find.text('Add another'));
    await _tap(tester, find.text('Undo'));
    expect(app.transactions, isEmpty);
    expect(find.textContaining('₹7 saved'), findsNothing);
    expect(find.text('Record deleted'), findsOneWidget);
    await _tap(tester, find.byTooltip('Close'));
    expect(find.text('Open'), findsOneWidget);
  });

  testWidgets('today and yesterday are one tap apart', (tester) async {
    await _mount(tester, _book());
    await _tap(tester, find.text('Open'));
    await _tap(tester, find.text('Yesterday'));
    expect(find.byTooltip('Change to today'), findsOneWidget);
    await _tap(tester, find.byTooltip('Change to today'));
    expect(find.byTooltip('Change to yesterday'), findsOneWidget);
  });

  for (final text in [1.0, 2.0]) {
    testWidgets('fits a small phone at text size $text', (tester) async {
      await _mount(tester, _book(), size: const Size(320, 640), text: text);
      await _tap(tester, find.text('Open'));
      await _tap(tester, find.byTooltip('More record details'));
      expect(tester.takeException(), isNull);
    });
  }

  for (final shortcut in AppShortcut.values) {
    testWidgets('the ${shortcut.name} shortcut opens its page once', (
      tester,
    ) async {
      final app = _book();
      await _mount(tester, app);
      app.requestShortcut(shortcut);
      await tester.pumpAndSettle();
      if (shortcut == AppShortcut.shopping) {
        expect(find.byType(ListsScreen), findsOneWidget);
      } else {
        final form = tester.widget<EntryFormScreen>(
          find.byType(EntryFormScreen),
        );
        expect(form.entry.name, shortcut.name);
      }
      expect(app.shortcutRequest, isNull);
    });
  }
}
