import 'dart:async';

import 'package:finance_app/app_state.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/ui/screens/import_review.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

typedef _Preview = ({List<StatementLine> lines, String source});

const _other = LedgerAccount(
  id: 'another-account',
  name: 'Other account',
  kind: AccountKind.asset,
  ownerId: 'me',
);

_Preview _statement(String label, {int signed = -25000}) => (
  lines: [StatementLine(label, DateTime(2026, 11, 1), label, signed)],
  source: '$label.csv',
);

Widget _screen(AppController app, Future<_Preview?> Function() load) =>
    MaterialApp(
      home: AppScope(
        controller: app,
        child: ImportReview(loadStatement: load),
      ),
    );

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

void main() {
  for (final fail in [false, true]) {
    testWidgets(
      'changing accounts clears old rows when next pick ${fail ? 'fails' : 'cancels'}',
      (tester) async {
        final app = decodeBook(null, 'Fixture');
        addTearDown(app.dispose);
        final initial = app.repo.accountsFor('me').single;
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

        await _tap(tester, find.text('Choose statement'));
        await _tap(tester, find.text('Add as expense'));
        expect(
          app.repo.transactionsFor('me').single.postings.first.accountId,
          initial.id,
        );

        await _tap(tester, find.byType(DropdownButton<String>));
        await _tap(tester, find.text(_other.name).last);
        expect(find.text('Statement preview'), findsNothing);
        await _tap(tester, find.text('Choose statement'));

        expect(find.text('First statement'), findsNothing);
        expect(find.text('Add as expense'), findsNothing);
        if (fail) expect(find.text('Unsupported file.'), findsOneWidget);
        expect(app.repo.transactionsFor('me'), hasLength(1));

        await _tap(tester, find.text('Choose statement'));
        expect(find.text('Second statement'), findsOneWidget);
        await _tap(tester, find.text('Add as income'));
        expect(
          app.repo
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
    expect(second.repo.transactionsFor('me'), isEmpty);
  });
  testWidgets('open match cannot commit after its target account changes', (
    tester,
  ) async {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final initial = app.repo.accountsFor('me').single;
    app.addAccount(_other);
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
    final option = find.textContaining('Manual expense ·');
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
    expect(app.repo.transactionsFor('me'), hasLength(1));
  });
}
