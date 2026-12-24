import 'dart:io';

import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/quick_fill.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/ledger_icons.dart';
import 'package:finance_app/ui/screens/add_sheet/add_sheet.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerTransaction _expense(String title, int day, {String category = 'Food'}) =>
    LedgerTransaction(
      id: '$title-$day',
      workspaceId: 'me',
      title: title,
      date: DateTime(2026, 12, day),
      kind: TransactionKind.expense,
      category: category,
      postings: const [Posting('bank', -100), Posting('expense', 100)],
    );

void main() {
  setUpAll(() => kUseGoogleFonts = false);

  testWidgets('income is left of expense, nearest the thumb', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    late BuildContext page;
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: Scaffold(
            body: Builder(
              builder: (context) {
                page = context;
                return const SizedBox.expand();
              },
            ),
          ),
        ),
      ),
    );
    showAddSheet(page);
    await tester.pumpAndSettle();
    Offset at(String label) => tester.getCenter(find.text(label));
    expect(at('Income').dy, at('Expense').dy);
    expect(at('Income').dx, lessThan(at('Expense').dx));
    expect(at('Expense').dy, greaterThan(at('Transfer').dy));
    for (final kind in TransactionKind.values) {
      expect(find.byIcon(kindIcon(kind)), findsWidgets);
    }
    expect(categoryIcon('Repayment'), kindIcon(TransactionKind.repayment));
  });

  test('white text reads on every record button', () {
    for (final kind in TransactionKind.values) {
      final contrast = 1.05 / (kindFill(kind).computeLuminance() + .05);
      expect(contrast, greaterThan(4.5), reason: '$kind');
    }
  });

  test('earlier notes are offered newest first, without repeats', () {
    final history = [
      _expense('Metro card', 1),
      _expense('Medicines for Amma', 3),
      _expense('metro card', 5),
      _expense('Dinner at Mess', 4),
      _expense('Meals', 6, category: 'Meals'),
    ];
    List<String> offer(String typed) =>
        noteSuggestions(history, typed, kind: TransactionKind.expense);
    expect(offer('me'), ['metro card', 'Medicines for Amma', 'Dinner at Mess']);
    expect(offer('Metro card'), isEmpty);
    expect(offer(' '), isEmpty);
    expect(
      noteSuggestions(history, 'me', kind: TransactionKind.income),
      isEmpty,
    );
  });

  test('money goes out as ↗ and comes in as ↙, from one place', () {
    expect(kindIcon(TransactionKind.expense), Icons.north_east_rounded);
    expect(kindIcon(TransactionKind.income), Icons.south_west_rounded);
    final diagonal = RegExp(r'Icons\.(north|south)_(east|west)|[↖↘]');
    for (final file in Directory('lib').listSync(recursive: true)) {
      if (file is! File || !file.path.endsWith('.dart')) continue;
      if (file.path.endsWith('ledger_icons.dart')) continue;
      expect(
        diagonal.hasMatch(file.readAsStringSync()),
        isFalse,
        reason: '${file.path} should use kindIcon',
      );
    }
  });
}
