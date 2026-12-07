import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/screens/home/spending_card.dart';
import 'package:finance_app/ui/screens/import_review/import_review.dart';
import 'package:finance_app/ui/screens/transactions/transactions_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const _category = 'Groceries and household essentials';
const _title = 'Synthetic grocery transaction';

LedgerTransaction _expense(
  String id,
  DateTime date,
  int amount,
  String category, {
  String? refundOf,
  RecordStatus status = RecordStatus.verified,
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  date: date,
  title: refundOf == null ? _title : 'Refund of an earlier purchase',
  kind: TransactionKind.expense,
  category: category,
  refundOf: refundOf,
  status: status,
  postings: [Posting('cash', -amount), Posting('expense', amount)],
);

DateTime _dashboardDay(int monthOffset, int day) {
  final today = DateTime.now();
  return DateTime(today.year, today.month + monthOffset, day);
}

AppController _fixture() {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  return app;
}

Future<void> _mount(
  WidgetTester tester,
  AppController app,
  Widget child,
) async {
  kUseGoogleFonts = false;
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(320, 640);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    BookScope(
      controller: app,
      child: MaterialApp(
        theme: buildTheme(),
        home: Scaffold(body: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder get _scrollable => find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

Future<void> _tap(WidgetTester tester, Finder finder) async {
  if (finder.hitTestable().evaluate().isEmpty) {
    await tester.scrollUntilVisible(finder, 130, scrollable: _scrollable.last);
  }
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  test('secondary text has readable contrast against the card and canvas', () {
    double contrast(Color background, Color foreground) {
      final a = background.computeLuminance() + .05;
      final b = foreground.computeLuminance() + .05;
      return a > b ? a / b : b / a;
    }

    for (final background in [K.surface, K.canvas]) {
      for (final text in [K.small.color!, K.label.color!, K.eyebrow.color!]) {
        expect(contrast(background, text), greaterThanOrEqualTo(4.5));
      }
    }
  });

  testWidgets('statement preview identifies its target account at large text', (
    tester,
  ) async {
    final app = _fixture();
    await _mount(
      tester,
      app,
      ImportReview(
        loadStatement: () async => (
          source: 'synthetic-november-2026-household-statement.csv',
          lines: [StatementLine('row', _dashboardDay(0, 10), _title, -2200)],
        ),
      ),
    );
    await _tap(tester, find.text('Choose statement'));
    final target = find.textContaining('Account: Cash');
    await tester.scrollUntilVisible(target, 125, scrollable: _scrollable.first);
    expect(target, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'compact spending card shows net spending and masks it in semantics',
    (tester) async {
      final app = _fixture();
      final sem = tester.ensureSemantics();
      try {
        app.addTransaction(
          _expense('prior', _dashboardDay(-1, 10), 100000, 'Travel'),
        );
        app.addTransaction(
          _expense('current', _dashboardDay(0, 10), 100000, _category),
        );
        app.addTransaction(
          _expense(
            'refund',
            _dashboardDay(0, 12),
            -60000,
            'Travel',
            refundOf: 'prior',
          ),
        );
        await _mount(
          tester,
          app,
          const SingleChildScrollView(child: SpendingCard()),
        );

        expect(find.text('NET SPENDING'), findsOneWidget);
        expect(find.text('₹400.00'), findsOneWidget);
        expect(find.text('−60% vs prior month'), findsOneWidget);
        expect(find.text(_category), findsOneWidget);
        expect(find.text('100%'), findsOneWidget);
        expect(tester.takeException(), isNull);

        app.toggleBalance();
        await tester.pumpAndSettle();
        expect(find.text('₹ ••••'), findsOneWidget);
        expect(
          find.bySemanticsLabel(RegExp(r'₹(400|1,000|1000)')),
          findsNothing,
        );
        expect(find.textContaining('vs prior month'), findsNothing);
      } finally {
        sem.dispose();
      }
    },
  );

  testWidgets('Home chart puts linked refunds in the edited category', (
    tester,
  ) async {
    final app = _fixture();
    final original = _expense(
      'purchase',
      _dashboardDay(0, 9),
      60000,
      'Shopping',
    );
    app.addTransaction(original);
    app.addTransaction(
      _expense(
        'refund',
        _dashboardDay(0, 10),
        -30000,
        'Shopping',
        refundOf: original.id,
      ),
    );
    app.addTransaction(
      _expense('other', _dashboardDay(0, 11), 15000, 'Travel'),
    );
    await _mount(
      tester,
      app,
      const SingleChildScrollView(child: SpendingCard()),
    );

    app.revise(original, original.revised(category: 'Groceries'));
    await tester.pumpAndSettle();
    expect(find.text('Groceries'), findsOneWidget);
    expect(find.text('Travel'), findsOneWidget);
    expect(find.text('67%'), findsOneWidget);
    expect(find.text('33%'), findsOneWidget);
    expect(find.text('₹450.00'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a refund-only month is not shown as an empty chart', (
    tester,
  ) async {
    final app = _fixture();
    app.addTransaction(
      _expense('prior', _dashboardDay(-1, 10), 100000, 'Travel'),
    );
    app.addTransaction(
      _expense(
        'refund',
        _dashboardDay(0, 12),
        -60000,
        'Travel',
        refundOf: 'prior',
      ),
    );
    await _mount(
      tester,
      app,
      const SingleChildScrollView(child: SpendingCard()),
    );
    expect(find.text('−₹600.00'), findsOneWidget);
    expect(find.text('Refunds exceeded spending this month.'), findsOneWidget);
  });

  testWidgets('a refund is a credit, not a second debit in Activity', (
    tester,
  ) async {
    final app = _fixture();
    app.addTransaction(
      _expense('prior', DateTime(2026, 10, 10), 100000, 'Travel'),
    );
    app.addTransaction(
      _expense(
        'refund',
        DateTime(2026, 11, 12),
        -60000,
        'Travel',
        refundOf: 'prior',
      ),
    );
    await _mount(tester, app, const TransactionsScreen());
    final credit = find.text('+₹600');
    await tester.scrollUntilVisible(credit, 170, scrollable: _scrollable.first);
    expect(credit, findsOneWidget);
    expect(find.text('Refund'), findsOneWidget);
    expect(find.text('−₹600'), findsNothing);
  });

  testWidgets(
    'activity search and review filter are easy to clear independently',
    (tester) async {
      final app = _fixture();
      app.addTransaction(
        _expense(
          'one',
          DateTime(2026, 11, 10),
          2200,
          'Groceries',
          status: RecordStatus.needsReview,
        ),
      );
      await _mount(tester, app, const TransactionsScreen());

      final search = find.byType(TextField);
      await tester.scrollUntilVisible(
        search,
        130,
        scrollable: _scrollable.first,
      );
      await tester.enterText(search, 'not a match');
      await tester.pumpAndSettle();
      await _tap(tester, find.byTooltip('Clear search'));
      expect(tester.widget<TextField>(search).controller!.text, isEmpty);

      await _tap(tester, find.text('Filters'));
      await _tap(tester, find.text('Needs review only'));
      await _tap(tester, find.text('Apply filters'));
      final remove = find.byTooltip('Remove needs review filter');
      await _tap(tester, remove);
      expect(remove, findsNothing);
      await tester.scrollUntilVisible(
        find.text('Filters'),
        -110,
        scrollable: _scrollable.first,
      );
      expect(find.text('Filters'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );
}
