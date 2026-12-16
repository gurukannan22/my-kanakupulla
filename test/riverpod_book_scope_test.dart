import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/investment_funding.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

AppController _book(String title) {
  final book = decodeBook(null, title);
  addTearDown(book.dispose);
  book.addGoal(
    Goal(
      id: 'same-goal-id',
      workspaceId: 'me',
      title: title,
      savedPaise: 0,
      targetPaise: 50000,
      detail: '',
    ),
  );
  return book;
}

Widget _goalSummary(AppController book) => BookScope(
  controller: book,
  child: Consumer(
    builder: (_, ref, _) {
      final goal = ref.watch(bookGoalsProvider).single;
      return Text('${goal.title}: ${goal.savedPaise}');
    },
  ),
);

void main() {
  testWidgets('replacing a book drops its cached goals and notifications', (
    tester,
  ) async {
    final first = _book('First book');
    final second = _book('Second book');

    Future<void> open(AppController book) => tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: _goalSummary(book),
      ),
    );

    await open(first);
    first.contribute(first.goals.single, 1000);
    await tester.pump();
    expect(find.text('First book: 1000'), findsOneWidget);

    await open(second);
    expect(find.text('Second book: 0'), findsOneWidget);
    first.contribute(first.goals.single, 1000);
    await tester.pump();
    expect(find.text('First book: 2000'), findsNothing);
    expect(find.text('Second book: 0'), findsOneWidget);

    second.contribute(second.goals.single, 3000);
    await tester.pump();
    expect(find.text('Second book: 3000'), findsOneWidget);
  });

  testWidgets('confirming a linked RD payment refreshes progress once', (
    tester,
  ) async {
    final book = _book('Laptop');
    book.addAccount(
      const LedgerAccount(
        id: 'bank',
        name: 'Bank',
        kind: AccountKind.asset,
        ownerId: 'me',
      ),
    );
    book.addAccount(
      const LedgerAccount(
        id: 'rd',
        name: 'RD',
        kind: AccountKind.asset,
        ownerId: 'me',
        icon: 'rd',
      ),
      funding: InvestmentFunding(
        sourceId: 'bank',
        amountPaise: 20000,
        dueDate: DateTime(2025, 1, 1),
        goalId: book.goals.single.id,
      ),
    );
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: _goalSummary(book),
      ),
    );
    final plan = book.items.single;
    expect(book.recordPlan(plan), isTrue);
    expect(book.recordPlan(plan), isFalse);
    await tester.pump();
    expect(find.text('Laptop: 20000'), findsOneWidget);
    expect(book.transactions, hasLength(1));
  });

  testWidgets('a selected setting ignores unrelated book changes', (
    tester,
  ) async {
    final book = _book('Laptop');
    var builds = 0;
    await tester.pumpWidget(
      BookScope(
        controller: book,
        child: Consumer(
          builder: (_, ref, _) {
            ref.watch(
              bookStateProvider.select((state) => state.controller.showBalance),
            );
            builds++;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    expect(builds, 1);
    book.contribute(book.goals.single, 1000);
    await tester.pump();
    expect(builds, 1);

    book.toggleBalance();
    await tester.pump();
    expect(builds, 2);
  });
}
