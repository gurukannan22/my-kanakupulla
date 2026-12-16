import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/screens/planner/planner_screen.dart';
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

  test(
    'a confirmed card remains the destination after restoring a statement',
    () {
      final app = fixture();
      addTearDown(app.dispose);
      final legacy = PlannerItem.fromJson({
        ...statement.toJson(),
        'account': 'card-a',
      });
      app.saveItem(legacy);
      expect(app.repay(legacy, 2500, 'bank', 'card-b'), isTrue);

      final restored = decodeBook(encodeBook(app), 'Test');
      addTearDown(restored.dispose);
      final remaining = restored.items.single;
      expect(restored.repay(remaining, 7500, 'bank', 'card-a'), isFalse);
      expect(restored.transactions, hasLength(1));
      expect(restored.items.single.amount, 7500);
      expect(restored.repay(remaining, 7500, 'bank', 'card-b'), isTrue);
      expect(restored.items.single.done, isTrue);
      expect(restored.transactions, hasLength(2));
      expect(
        restored.transactions.map((t) => t.postings.last.accountId),
        everyElement('card-b'),
      );
    },
  );

  test('an archived statement card cannot be replaced on repayment', () {
    final app = fixture();
    addTearDown(app.dispose);
    expect(app.repay(statement, 2500, 'bank', 'card-b'), isTrue);
    final card = app.accounts.firstWhere((a) => a.id == 'card-b');
    app.editAccount(card, card.name, card.openingPaise, archived: true);
    final remaining = app.items.single;

    expect(app.repay(remaining, 7500, 'bank', 'card-b'), isFalse);
    expect(app.repay(remaining, 7500, 'bank', 'card-a'), isFalse);
    expect(app.items.single.amount, 7500);
    expect(app.transactions, hasLength(1));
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
      BookScope(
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
    final fields = find.byType(SheetSelectField<String>);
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
    await tap(entry);
    expect(find.text('Credit card: Second card'), findsOneWidget);
    expect(find.text('First card'), findsNothing);
    expect(fields, findsOneWidget);
    await tap(fields.first);
    await tap(find.text('Fixture bank').last);
    await tap(next);
    await tester.enterText(find.byType(TextFormField), '75');
    await tap(find.widgetWithText(FilledButton, 'Record'));
    expect(app.items.single.done, isTrue);
    expect(app.transactions, hasLength(2));
    expect(
      app.transactions.map((t) => t.postings.last.accountId),
      everyElement('card-b'),
    );
    expect(tester.takeException(), isNull);
  });
}
