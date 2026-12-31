import 'dart:convert';
import 'dart:io';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/dues.dart';
import 'package:finance_app/application/earlier_copies.dart';
import 'package:finance_app/data/device_book_transfer.dart';
import 'package:finance_app/data/device_copies.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/supabase_db.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';

import 'full_book.dart';

class _NoCopies implements DeviceCopies {
  @override
  Future<void> keep(
    String text,
    CopyReason reason, {
    bool important = false,
  }) async {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// The figures the owner sees, as 1.0.24 worked them out for the same book.
Map<String, Object?> _figures(AppController app) {
  final now = DateTime(2026, 12, 31, 12);
  final records = app.ledger.transactionsFor('me');
  final accounts = app.ledger.accountsFor('me');
  final entries = cashEntries(records);
  return {
    for (final a in accounts) 'balance ${a.id}': accountBalance(a, records),
    'net worth': accounts.fold<int>(
      0,
      (sum, a) => sum + accountBalance(a, records),
    ),
    'income': entries.fold<int>(0, (sum, e) => sum + e.income),
    'spent': entries.fold<int>(0, (sum, e) => sum + e.expense),
    for (final e in entries)
      'category ${e.record.id}': '${e.category} ${e.expense} ${e.income}',
    for (final b in app.budgetsFor('me'))
      'budget ${b.id}': budgetSpent(
        b,
        records,
        now,
        through: now,
        budgets: app.budgets,
      ),
    for (final d in app.debtsFor('me'))
      'debt ${d.id}': '${d.remainingPaise} ${d.isClosed}',
    for (final g in app.goals)
      'goal ${g.id}': '${g.savedPaise} ${g.targetPaise} ${g.active}',
    for (final l in app.goldLoans) 'pledge ${l.id}': '${l.balance(now)}',
    'dues': [
      for (final d in app.duesWithin(60, now: now)) '${d.date} ${d.amount}',
    ],
    'records': records.length,
  };
}

void main() {
  final saved = jsonDecode(
    File('test/fixtures/book_1_0_24.json').readAsStringSync(),
  ) as Map<String, dynamic>;

  void unchanged(AppController app, {List<String> except = const []}) {
    bool counts(String line) => !except.any(line.startsWith);
    expect(
      bookLines(app).where(counts),
      List<String>.from(saved['lines'] as List).where(counts),
    );
    expect(jsonDecode(jsonEncode(_figures(app))), saved['figures']);
  }

  test('the cloud copy of 1.0.24 opens with nothing lost or changed', () {
    final app = emptyBook();
    addTearDown(app.dispose);
    SupabaseDbService(
      '11111111-1111-4111-8111-111111111111',
      app,
    ).restore(saved['cloud'] as Object);
    unchanged(app);
  });

  test('a backup file of 1.0.24 opens with nothing lost or changed', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final app = decodeBook(null, 'Owner');
    addTearDown(app.dispose);
    final file = await DeviceBookTransfer(
      app,
      _NoCopies(),
      const FlutterSecureStorage(),
    ).openFile(jsonEncode(saved['backup']));
    await file.add();
    // These two belong to the phone, so a file never sets them.
    unchanged(app, except: ['autoSaveLimit', 'autoSms']);
  });
}
