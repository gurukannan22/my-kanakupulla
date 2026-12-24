import 'package:finance_app/application/device_services.dart';

import 'dart:async';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/ui/common/choice_dialog.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/ui/screens/import_review/import_review.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Preview = PickedStatement;

const _other = LedgerAccount(
  id: 'another-account',
  name: 'Other account',
  kind: AccountKind.asset,
  ownerId: 'me',
);

_Preview _statement(String label, {int signed = -25000}) => PickedStatement(
  lines: [StatementLine(label, DateTime(2026, 11, 1), label, signed)],
  source: '$label.csv',
);

Widget _screen(AppController app, Future<_Preview?> Function() load) =>
    MaterialApp(
      home: BookScope(
        controller: app,
        child: ImportReview(loadStatement: load),
      ),
    );

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('statement review offers account setup when no accounts exist', (
    tester,
  ) async {
    final app = AppController(repo: InMemoryLedger(), local: true);
    addTearDown(app.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          home: ImportReview(loadStatement: () async => _statement('History')),
        ),
      ),
    );
    await _tap(tester, find.text('Add an account'));
    expect(
      tester
          .widget<AddAccountScreen>(find.byType(AddAccountScreen))
          .initiallyTogether,
      isFalse,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Account name'),
      'Statement bank',
    );
    await _tap(tester, find.widgetWithText(FilledButton, 'Add account'));
    expect(find.text('Statement bank'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Choose statement'));
    expect(find.text('History'), findsOneWidget);
  });

  testWidgets(
    'select a destination before opening a file in a multi-account book',
    (tester) async {
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      tester.view.physicalSize = const Size(320, 760);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);

      final cash = app.ledger.accountsFor('me').single;
      app.addAccount(_other);
      var loads = 0;
      await tester.pumpWidget(
        _screen(app, () async {
          loads++;
          return _statement('Bank debit');
        }),
      );

      final choose = find.widgetWithText(FilledButton, 'Choose statement');
      final selector = find.byType(SheetSelectField<String>);
      final scroll = find.byType(Scrollable).first;
      await tester.scrollUntilVisible(choose, 140, scrollable: scroll);
      expect(tester.widget<FilledButton>(choose).onPressed, isNull);
      expect(find.textContaining('Scanned PDFs'), findsNothing);
      await _tap(tester, find.text('Supported file formats'));
      expect(find.textContaining('Scanned PDFs'), findsOneWidget);
      await _tap(tester, find.text('Supported file formats'));
      expect(loads, 0);
      expect(find.text('Statement preview'), findsNothing);

      await tester.scrollUntilVisible(selector, -140, scrollable: scroll);
      await _tap(tester, selector);
      await _tap(tester, find.text(_other.name).last);
      await tester.scrollUntilVisible(choose, 140, scrollable: scroll);
      await _tap(tester, choose);
      final preview = find.textContaining('Account: Other account');
      await tester.scrollUntilVisible(preview, 140, scrollable: scroll);
      expect(preview, findsOneWidget);
      final add = find.text('Add as expense');
      await tester.scrollUntilVisible(add, 140, scrollable: scroll);
      await _tap(tester, add);
      final entries = app.ledger.transactionsFor('me');
      expect(entries.single.postings.first.accountId, _other.id);
      expect(accountBalance(cash, entries), cash.openingPaise);
      expect(loads, 1);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('an archived account only loads a statement when selected', (
    tester,
  ) async {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final cash = app.ledger.accountsFor('me').single;
    app.editAccount(cash, cash.name, cash.openingPaise, archived: true);
    await tester.pumpWidget(_screen(app, () async => _statement('History')));
    final choose = find.widgetWithText(FilledButton, 'Choose statement');
    expect(tester.widget<FilledButton>(choose).onPressed, isNull);

    await _tap(tester, find.byType(SheetSelectField<String>));
    await _tap(tester, find.text('${cash.name} (archived)').last);
    await _tap(tester, choose);
    expect(find.text('History'), findsOneWidget);
  });

  testWidgets(
    'an explicit destination does not carry over to a different book',
    (tester) async {
      final first = decodeBook(null, 'First')..addAccount(_other);
      final second = decodeBook(null, 'Second')..addAccount(_other);
      addTearDown(first.dispose);
      addTearDown(second.dispose);
      Future<_Preview?> load() async => _statement('Bank debit');
      await tester.pumpWidget(_screen(first, load));
      await _tap(tester, find.byType(SheetSelectField<String>));
      await _tap(tester, find.text(_other.name).last);
      final choose = find.widgetWithText(FilledButton, 'Choose statement');
      expect(tester.widget<FilledButton>(choose).onPressed, isNotNull);

      await tester.pumpWidget(_screen(second, load));
      await tester.pumpAndSettle();
      expect(tester.widget<FilledButton>(choose).onPressed, isNull);
    },
  );

  for (final fail in [false, true]) {
    testWidgets(
      'changing accounts clears old rows when next pick ${fail ? 'fails' : 'cancels'}',
      (tester) async {
        final app = decodeBook(null, 'Fixture');
        addTearDown(app.dispose);
        final initial = app.ledger.accountsFor('me').single;
        app.addAccount(_other);
        var loads = 0;
        await tester.pumpWidget(
          _screen(app, () async {
            switch (loads++) {
              case 0:
                return _statement('First statement');
              case 1:
                if (fail) throw const FormatException('Unsupported file.');
                return null;
              default:
                return _statement('Second statement', signed: 30000);
            }
          }),
        );

        await _tap(tester, find.byType(SheetSelectField<String>));
        await _tap(tester, find.text(initial.name).last);
        await _tap(tester, find.text('Choose statement'));
        await _tap(tester, find.text('Add as expense'));
        expect(
          app.ledger.transactionsFor('me').single.postings.first.accountId,
          initial.id,
        );

        await _tap(tester, find.byType(SheetSelectField<String>));
        await _tap(tester, find.text(_other.name).last);
        expect(find.text('Statement preview'), findsNothing);
        await _tap(tester, find.text('Choose statement'));

        expect(find.text('First statement'), findsNothing);
        expect(find.text('Add as expense'), findsNothing);
        if (fail) expect(find.text('Unsupported file.'), findsOneWidget);
        expect(app.ledger.transactionsFor('me'), hasLength(1));

        await _tap(tester, find.text('Choose statement'));
        expect(find.text('Second statement'), findsOneWidget);
        await _tap(tester, find.text('Add as income'));
        expect(
          app.ledger
              .transactionsFor('me')
              .map(
                (t) =>
                    (t.postings.first.accountId, t.postings.first.amountPaise),
              ),
          unorderedEquals([(initial.id, -25000), (_other.id, 30000)]),
        );
      },
    );
  }

  testWidgets('cancel on same account preserves the loaded preview', (
    tester,
  ) async {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    var loads = 0;
    await tester.pumpWidget(
      _screen(
        app,
        () async => loads++ == 0 ? _statement('First statement') : null,
      ),
    );

    await _tap(tester, find.text('Choose statement'));
    await _tap(tester, find.text('Choose statement'));

    expect(find.text('First statement'), findsOneWidget);
    expect(find.text('Add as expense'), findsOneWidget);
  });

  testWidgets('an in-flight statement cannot land in a different book', (
    tester,
  ) async {
    final first = decodeBook(null, 'First');
    final second = decodeBook(null, 'Second');
    addTearDown(first.dispose);
    addTearDown(second.dispose);
    final pending = Completer<_Preview?>();
    Future<_Preview?> load() => pending.future;
    await tester.pumpWidget(_screen(first, load));

    await _tap(tester, find.text('Choose statement'));
    expect(find.text('Reading…'), findsOneWidget);
    await tester.pumpWidget(_screen(second, load));
    pending.complete(_statement('First statement'));
    await tester.pumpAndSettle();

    expect(find.text('Choose statement'), findsOneWidget);
    expect(find.text('First statement'), findsNothing);
    expect(find.text('Add as expense'), findsNothing);
    expect(second.ledger.transactionsFor('me'), isEmpty);
  });
  testWidgets('open match cannot commit after its target account changes', (
    tester,
  ) async {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final initial = app.ledger.accountsFor('me').single;
    final existing = LedgerTransaction(
      id: 'manual-fixture',
      workspaceId: 'me',
      title: 'Manual expense',
      date: DateTime(2026, 11, 1),
      kind: TransactionKind.expense,
      postings: [Posting(initial.id, -25000), const Posting('expense', 25000)],
    );
    app.addTransaction(existing);
    await tester.pumpWidget(
      _screen(app, () async => _statement('First statement')),
    );

    await _tap(tester, find.text('Choose statement'));
    await _tap(tester, find.text('Match existing record'));
    final option = find.widgetWithText(ChoiceDialogRow, 'Manual expense');
    expect(option, findsOneWidget);

    app.editAccount(
      initial,
      initial.name,
      initial.openingPaise,
      archived: true,
    );
    await tester.pumpAndSettle();
    await _tap(tester, option);

    expect(app.matchedImports, isEmpty);
    expect(find.text('Statement preview'), findsNothing);
    expect(app.ledger.transactionsFor('me'), hasLength(1));
  });
}
