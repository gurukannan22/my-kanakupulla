import 'dart:convert';
import 'dart:io';

import 'package:finance_app/app_state.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/mcp_action.dart';
import 'package:finance_app/data/statements.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/screens/data_controls.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

const _pass = 'fixture-password-only';
const _correctionFile = 'test/fixtures/mcp-correction.backup';

AppController _withSms() {
  final app = decodeBook(null, 'Fixture');
  final account = app.repo.accountsFor('me').single;
  app.addTransaction(
    StatementLine(
      'sms-1',
      DateTime(2026, 11, 14, 19),
      'SMS debit',
      -64000,
    ).entry('me', account, 'SMS'),
  );
  return app;
}

McpAction _addAction([Map<String, Object?> overrides = const {}]) =>
    McpAction.decode(
      jsonEncode({
        'format': 'kanakupulla-mcp-action-1',
        'id': List.filled(64, 'b').join(),
        'type': 'add',
        'kind': 'expense',
        'accountId': 'cash',
        'accountName': 'Cash',
        'title': 'Fixture tea',
        'category': 'Dining',
        'date': '2026-11-15',
        'amountPaise': 4250,
        ...overrides,
      }),
    );

void main() {
  testWidgets('review and cancel a proposal before approving it', (
    tester,
  ) async {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(
          controller: app,
          child: DataControls(pickAiAction: () async => _addAction()),
        ),
      ),
    );
    final entry = find.text('Review AI change');
    await tester.scrollUntilVisible(entry, 250);
    await tester.tap(entry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.textContaining('Cash · 2026-11-15'), findsOneWidget);
    expect(find.textContaining('Fixture tea · ₹42.50'), findsOneWidget);
    expect(app.transactions, isEmpty);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(app.transactions, isEmpty);

    await tester.ensureVisible(entry);
    await tester.tap(entry);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    await tester.tap(find.text('Apply change'));
    await tester.pumpAndSettle();
    expect(app.transactions.single.amountPaise, 4250);
    expect(app.repo.transactionsFor('together'), isEmpty);
  });

  test(
    'decrypts a Node proposal and applies only once to the private book',
    () async {
      final app = _withSms();
      addTearDown(app.dispose);
      final file = await File(_correctionFile).readAsString();
      final action = await openMcpAction((file, _pass));
      expect(reviewMcpAction(app, action).original!.amountPaise, 64000);
      expect(app.transactions.single.amountPaise, 64000);
      applyMcpAction(app, action);
      expect(app.transactions.single.amountPaise, 62000);
      expect(app.transactions.single.status, RecordStatus.needsReview);
      expect(app.repo.transactionsFor('together'), isEmpty);
      final restored = decodeBook(encodeBook(app), 'Fixture');
      addTearDown(restored.dispose);
      expect(restored.transactions.single.amountPaise, 62000);
      expect(() => applyMcpAction(restored, action), throwsFormatException);
      expect(
        restored.history.where((e) => e['action'] == 'AI correction approved'),
        hasLength(1),
      );
      expect(
        restored.history.where((e) => e['action'] == 'Before edit'),
        hasLength(1),
      );
      final statement = StatementLine(
        'posted-620',
        DateTime(2026, 11, 14),
        'Dinner',
        -62000,
      );
      restored.matchImport(
        statement.entry('me', restored.accounts.single, '').id,
        restored.transactions.single,
        'Statement',
      );
      expect(restored.transactions.single.status, RecordStatus.verified);
    },
  );

  test('adds a balanced provisional transaction without a rule overriding approval', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    final action = _addAction();
    expect(reviewMcpAction(app, action).original, isNull);
    expect(app.transactions, isEmpty);
    applyMcpAction(app, action);
    expect(app.transactions.single.title, 'Fixture tea');
    expect(app.transactions.single.category, 'Dining');
    expect(app.transactions.single.status, RecordStatus.provisional);
    expect(app.transactions.single.postings.map((p) => p.amountPaise), [
      -4250,
      4250,
    ]);
    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    expect(() => applyMcpAction(restored, action), throwsFormatException);
    expect(restored.transactions.single.amountPaise, 4250);
  });

  test(
    'rejects stale, invalid and foreign proposals without changing data',
    () async {
      final app = _withSms();
      addTearDown(app.dispose);
      final file = await File(_correctionFile).readAsString();
      final action = await openMcpAction((file, _pass));
      final old = app.transactions.single;
      app.revise(old, old.revised(amount: 63000));
      expect(() => applyMcpAction(app, action), throwsFormatException);
      expect(
        () => applyMcpAction(app, _addAction({'accountName': 'Wrong book'})),
        throwsFormatException,
      );
      expect(() => _addAction({'date': '2026-02-30'}), throwsFormatException);
      expect(() => _addAction({'amountPaise': 0}), throwsFormatException);
      expect(
        () => _addAction({'workspace': 'together'}),
        throwsFormatException,
      );
      await expectLater(
        openMcpAction((file, 'wrong-synthetic-key')),
        throwsA(anything),
      );
      expect(app.transactions.single.amountPaise, 63000);
    },
  );
}
