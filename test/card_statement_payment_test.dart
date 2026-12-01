import 'package:finance_app/app_state.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/screens/planner.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

const statement = PlannerItem(
  id: 'fixture-statement',
  workspace: 'me',
  type: PlanType.card,
  title: 'January statement',
  amount: 10000,
);

AppController fixture() {
  final app = decodeBook(null, 'Test');
  for (final (id, name, icon, kind) in [
    ('bank', 'Fixture bank', 'bank', AccountKind.asset),
    ('loan', 'Fixture loan', 'loan', AccountKind.liability),
    ('card-a', 'First card', 'card', AccountKind.liability),
    ('card-b', 'Second card', 'card', AccountKind.liability),
  ]) {
    app.addAccount(
      LedgerAccount(id: id, name: name, icon: icon, kind: kind, ownerId: 'me'),
    );
  }
  app.saveItem(statement);
  return app;
}

void main() {
  test('a loan cannot receive a card repayment', () {
    final app = fixture();
    addTearDown(app.dispose);
    expect(app.repay(statement, 2000, 'bank', 'loan'), isFalse);
    expect(app.transactions, isEmpty);
    expect(app.items.single.amount, 10000);
  });

  testWidgets('narrow large-text form requires the correct card and bank', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = fixture();
    addTearDown(app.dispose);
    tester.view.physicalSize = const Size(320, 650);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      AppScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: const PlannerScreen(PlanType.card),
        ),
      ),
    );
    Future<void> tap(Finder finder) async {
      await tester.ensureVisible(finder);
      await tester.pumpAndSettle();
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    final entry = find.widgetWithText(TextButton, 'Record repayment');
    await tap(entry);
    await tap(find.widgetWithText(TextButton, 'Cancel'));
    expect(app.transactions, isEmpty);
    await tap(entry);

    final next = find.widgetWithText(FilledButton, 'Continue');
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    final fields = find.byType(DropdownButtonFormField<String>);
    await tap(fields.last);
    expect(find.text('Fixture loan'), findsNothing);
    await tap(find.text('Second card').last);
    expect(tester.widget<FilledButton>(next).onPressed, isNull);
    await tap(fields.first);
    await tap(find.text('Fixture bank').last);
    expect(tester.widget<FilledButton>(next).onPressed, isNotNull);
    await tap(next);
    await tester.enterText(find.byType(TextFormField), '25');
    await tap(find.widgetWithText(FilledButton, 'Record'));

    final payment = app.transactions.single;
    expect(payment.kind, TransactionKind.transfer);
    expect(payment.postings.first.accountId, 'bank');
    expect(payment.postings.first.amountPaise, -2500);
    expect(payment.postings.last.accountId, 'card-b');
    expect(payment.postings.last.amountPaise, 2500);
    expect(app.items.single.amount, 7500);
    expect(tester.takeException(), isNull);
  });
}
