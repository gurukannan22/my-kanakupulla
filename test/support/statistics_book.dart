import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';

/// A book with one income and one grocery expense today.
AppController statisticsBook() {
  final app = decodeBook(null, 'Fixture');
  void add(String title, String category, TransactionKind kind, int paise) =>
      app.addTransaction(
        LedgerTransaction(
          id: title,
          workspaceId: app.workspace,
          title: title,
          category: category,
          date: DateTime.now(),
          kind: kind,
          postings: kind == TransactionKind.income
              ? [Posting('bank', paise), Posting('income', -paise)]
              : [Posting('bank', -paise), Posting('expense', paise)],
        ),
      );
  add('Salary', 'Salary', TransactionKind.income, 5000000);
  add('Weekly shop', 'Groceries', TransactionKind.expense, 125000);
  return app;
}
