import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/app_language.dart';
import 'package:finance_app/ui/screens/planner/plan_hub.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('empty Plan rows say what they are for', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final today = DateTime(2026, 12, 23);
    expect(goalSummary(app), 'Save for a trip, a phone or a home');
    expect(budgetSummary(app, today), 'Set a limit for what you spend');
    expect(listSummary(app), 'Shopping and split bills');
    expect(savedSummary(app, PlanType.warranty), isNull);
  });

  test('budget row counts current budgets only', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final today = DateTime(2026, 12, 23, 18);
    app.saveBudget(
      Budget(
        id: 'old',
        workspaceId: 'me',
        title: 'Trip',
        limitPaise: 100000,
        startDate: DateTime(2026, 11),
        endDate: DateTime(2026, 11, 10),
      ),
    );
    expect(budgetSummary(app, today), 'Set a limit for what you spend');
    app.saveBudget(
      Budget(
        id: 'last-day',
        workspaceId: 'me',
        title: 'Gifts',
        limitPaise: 100000,
        startDate: DateTime(2026, 12, 20),
        endDate: DateTime(2026, 12, 23),
      ),
    );
    expect(budgetSummary(app, today), 'Within the limit');
  });

  testWidgets('the calendar writes the day first', (tester) async {
    late String text;
    await tester.pumpWidget(
      MaterialApp(
        locale: appLocale,
        supportedLocales: appLocales,
        localizationsDelegates: appLocalizations,
        home: Builder(
          builder: (context) {
            text = MaterialLocalizations.of(context)
                .formatCompactDate(DateTime(2026, 8, 5));
            return const SizedBox();
          },
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(text, '5/8/2026');
  });
}
