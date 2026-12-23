import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/planner/plan_presentation.dart';
import 'package:finance_app/ui/screens/planner/planner_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('every kind of plan has its own name and empty message', () {
    for (final type in PlanType.values) {
      expect(planItemNames[type], isNotNull, reason: type.name);
      expect(planEmpty[type], isNotNull, reason: type.name);
    }
  });

  testWidgets('the templates page asks for a template and opens its form', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: const PlannerScreen(PlanType.template),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('No templates yet'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Add template'));
    await tester.pumpAndSettle();
    expect(find.text('New template'), findsOneWidget);
    // The category is one line, as tall as the name above it.
    double height(String label) =>
        tester.getSize(find.widgetWithText(TextFormField, label)).height;
    expect(height('Category'), height('Name'));
  });
}
