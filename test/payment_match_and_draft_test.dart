import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/account_detail/edit_account_screen.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/screens/add_goal/add_goal_screen.dart';
import 'package:finance_app/ui/screens/planner/planned_transfer_dialog.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  for (final form in ['Goal', 'Account', 'Edit account']) {
    testWidgets('$form protects edited drafts on Back and Close', (
      tester,
    ) async {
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
                      builder: (_) => switch (form) {
                        'Goal' => const AddGoalScreen(),
                        'Account' => const AddAccountScreen(),
                        _ => EditAccountScreen(
                          account: app.accounts.firstWhere(
                            (account) => account.id == 'cash',
                          ),
                        ),
                      },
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
    });
  }

  testWidgets(
    'matches show posting direction and accounts with hidden amounts',
    (tester) async {
      kUseGoogleFonts = false;
      final record = LedgerTransaction(
        id: 't',
        workspaceId: 'me',
        title: 'Transfer',
        date: DateTime(2026, 10, 2),
        kind: TransactionKind.transfer,
        postings: const [Posting('one', -246800), Posting('two', 246800)],
      );
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: PlannedTransferDialog(
              matches: [record],
              showAmounts: false,
              accounts: [
                for (final id in ['one', 'two'])
                  LedgerAccount(
                    id: id,
                    name: 'Savings $id',
                    ownerId: 'me',
                    kind: AccountKind.asset,
                  ),
              ],
            ),
          ),
        ),
      );
      expect(find.text('Debit · Savings one'), findsOneWidget);
      expect(find.text('Credit · Savings two'), findsOneWidget);
      expect(find.textContaining('2,468'), findsNothing);
    },
  );
}
