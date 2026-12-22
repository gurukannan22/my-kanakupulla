import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/screens/add_goal/add_goal_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final goal in [true, false]) {
    testWidgets(
      '${goal ? "Goal" : "Account"} protects edited drafts on Back and Close',
      (tester) async {
        kUseGoogleFonts = false;
        final app = decodeBook(null, 'Fixture');
        addTearDown(app.dispose);
        await tester.pumpWidget(
          BookScope(
            controller: app,
            child: MaterialApp(
              home: Builder(
                builder: (context) => Scaffold(
                  body: TextButton(
                    onPressed: () => Navigator.push<void>(
                      context,
                      MaterialPageRoute(
                        builder: (_) => goal
                            ? const AddGoalScreen()
                            : const AddAccountScreen(),
                      ),
                    ),
                    child: const Text('Open form'),
                  ),
                ),
              ),
            ),
          ),
        );
        Future<void> open() async {
          await tester.tap(find.text('Open form'));
          await tester.pumpAndSettle();
        }

        await open();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        expect(find.text('Open form'), findsOneWidget);
        await open();
        await tester.enterText(find.byType(TextFormField).first, 'Test');
        await tester.pumpAndSettle();
        await tester.binding.handlePopRoute();
        await tester.pumpAndSettle();
        await tester.tap(find.text('Keep editing'));
        await tester.pumpAndSettle();
        expect(find.text('Test'), findsOneWidget);
        await tester.tap(find.byTooltip('Close'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Discard changes'));
        await tester.pumpAndSettle();
        expect(find.text('Open form'), findsOneWidget);
      },
    );
  }
}
