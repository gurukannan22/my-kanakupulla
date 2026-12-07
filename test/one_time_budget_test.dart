import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/screens/budgets/budgets_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction spend(String id, int amount, DateTime date) =>
    LedgerTransaction(
      id: id,
      workspaceId: 'me',
      date: date,
      title: id,
      kind: TransactionKind.expense,
      category: 'Travel',
      postings: [Posting('cash', -amount), Posting('expense', amount)],
    );

Budget trip() => Budget(
  id: 'trip',
  workspaceId: 'me',
  title: 'Goa trip',
  category: 'Travel',
  limitPaise: 2000000,
  startDate: DateTime(2026, 11, 28),
  endDate: DateTime(2026, 12, 3),
);

void main() {
  test('one-time budget counts spending inside its dates only', () {
    final tx = [
      spend('before', 1000, DateTime(2026, 11, 27, 23, 59)),
      spend('first day', 2000, DateTime(2026, 11, 28)),
      spend('across month', 3000, DateTime(2026, 12, 1, 12)),
      spend('last day', 4000, DateTime(2026, 12, 3, 22)),
      spend('after', 5000, DateTime(2026, 12, 4)),
    ];
    // The month argument does not matter for a one-time budget.
    expect(budgetSpent(trip(), tx, DateTime(2026, 1)), 9000);
    expect(
      budgetSpent(
        trip(),
        tx,
        DateTime(2026, 1),
        through: DateTime(2026, 12, 1),
      ),
      5000,
    );
  });

  test('one-time dates survive saving and loading the book', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.saveBudget(trip());
    app.saveBudget(
      const Budget(id: 'food', workspaceId: 'me', title: 'Food', limitPaise: 1),
    );
    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    final byId = {for (final b in restored.budgets) b.id: b};
    expect(byId['trip']!.oneTime, isTrue);
    expect(byId['trip']!.startDate, DateTime(2026, 11, 28));
    expect(byId['trip']!.endDate, DateTime(2026, 12, 3));
    expect(byId['food']!.oneTime, isFalse);
  });

  test('a broken stored range falls back to a repeating budget', () {
    expect(parseBudgetRange('2026-12-03', '2026-11-28'), (null, null));
    expect(parseBudgetRange('2026-12-03', null), (null, null));
  });

  testWidgets('One-time tab lists one-time budgets with their dates', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.saveBudget(trip());
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: const BudgetsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Goa trip'), findsNothing);

    await tester.tap(find.text('One-time'));
    await tester.pumpAndSettle();
    expect(find.text('Goa trip'), findsOneWidget);
    expect(find.text('28 Nov – 3 Dec 2026'), findsOneWidget);
    expect(find.byTooltip('Previous budget period'), findsNothing);

    await tester.tap(find.text('Goa trip'));
    await tester.pumpAndSettle();
    expect(find.text('Starts'), findsOneWidget);
    expect(find.text('28 Nov 2026'), findsOneWidget);
    expect(find.text('3 Dec 2026'), findsOneWidget);
  });

  testWidgets('adding from the One-time tab saves a dated budget', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: const BudgetsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('One-time'));
    await tester.pumpAndSettle();
    expect(find.text('No one-time budgets'), findsOneWidget);
    await tester.tap(find.byTooltip('Add budget'));
    await tester.pumpAndSettle();
    expect(find.text('Ends'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Diwali');
    await tester.enterText(find.byType(TextFormField).at(1), '5000');
    await tester.tap(find.text('Save budget'));
    await tester.pumpAndSettle();
    final saved = app.budgets.single;
    expect(saved.oneTime, isTrue);
    expect(saved.endDate!.difference(saved.startDate!).inDays, 6);
    expect(find.text('Diwali'), findsOneWidget);
  });
}
