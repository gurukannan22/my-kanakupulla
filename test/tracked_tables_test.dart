import 'dart:convert';

import 'package:finance_app/data/tracked_tables.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/tracked_plan.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite/sqflite.dart';

import 'full_book.dart';

/// Just enough of a database for the move: whole-table reads, inserts and
/// deletes by id.
class _Tables implements DatabaseExecutor {
  final rows = <String, List<Map<String, Object?>>>{};

  @override
  Future<int> insert(
    String table,
    Map<String, Object?> values, {
    String? nullColumnHack,
    ConflictAlgorithm? conflictAlgorithm,
  }) async {
    (rows[table] ??= []).add(values);
    return 1;
  }

  @override
  Future<int> delete(
    String table, {
    String? where,
    List<Object?>? whereArgs,
  }) async {
    expect(where, 'id = ?');
    rows[table]!.removeWhere((r) => r['id'] == whereArgs!.single);
    return 1;
  }

  @override
  Future<List<Map<String, Object?>>> query(
    String table, {
    bool? distinct,
    List<String>? columns,
    String? where,
    List<Object?>? whereArgs,
    String? groupBy,
    String? having,
    String? orderBy,
    int? limit,
    int? offset,
  }) async => [...?rows[table]];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  String json(PlannerItem item) => jsonEncode(item.toJson());

  test('the move keeps every plan, each in its own table', () async {
    final app = fullBook();
    addTearDown(app.dispose);
    final plans = {for (final i in app.itemsFor('me')) i.id: i};
    final db = _Tables()
      ..rows['planner_items'] = [
        for (final id in plans.keys) {'id': id},
      ];
    await moveTrackedPlans(db, (row) => plans[row['id']]!);

    expect(db.rows[subscriptionsTable]!.map((r) => r['id']), ['subscription']);
    expect(db.rows[refillsTable]!.map((r) => r['id']), ['refill']);
    expect(
      db.rows['planner_items']!.map((r) => r['id']),
      plans.keys.where((id) => id != 'subscription' && id != 'refill'),
    );
    for (final table in [subscriptionsTable, refillsTable]) {
      final row = db.rows[table]!.single;
      expect(row['whole'], isNull, reason: 'the columns hold all of it');
      expect(json(trackedItem(row)), json(plans[row['id']]!));
    }
  });

  test('a plan the columns cannot hold keeps a whole copy', () {
    final item = PlannerItem(
      id: 'odd',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Shared plan',
      amount: 100,
      date: DateTime(2027, 1, 5),
      note: 'Other',
      account: '',
      attachment: 'receipt.jpg',
      autoPost: true,
      payment: const PlannedPayment(
        preset: PaymentPreset.app,
        linkedListId: 'list',
      ),
    );
    final row = trackedRow(item, 0);
    expect(row['whole'], isNotNull);
    expect(json(trackedItem(row)), json(item));
  });
}
