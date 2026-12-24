import 'dart:convert';

import 'package:sqflite/sqflite.dart';

import '../domain/planner.dart';
import '../domain/tracked_plan.dart';

/// Tables of their own for tracked plans (KANA-41). `subscriptions` holds what
/// renews on a date: subscriptions, recharges, insurance and documents.
/// `refills` holds what is used up: medicines and supplies. The app works with
/// both as [PlannerItem], so forecasts and payments treat them like any plan.
Future<void> createTrackedTables(DatabaseExecutor db) async {
  await db.execute(
    'CREATE TABLE IF NOT EXISTS subscriptions ($_common, '
    'next_date TEXT, date_unknown INTEGER NOT NULL DEFAULT 0, '
    'interval_months INTEGER NOT NULL DEFAULT 0, '
    'every_days INTEGER NOT NULL DEFAULT 0, '
    'anchor_day INTEGER NOT NULL DEFAULT 0, '
    'auto_pay INTEGER NOT NULL DEFAULT 0, '
    'payments_left INTEGER, end_date TEXT)',
  );
  await db.execute(
    'CREATE TABLE IF NOT EXISTS refills ($_common, '
    'buy_by TEXT, anchor_day INTEGER NOT NULL DEFAULT 0, '
    "unit TEXT NOT NULL DEFAULT '', left_milli INTEGER, "
    'daily_use_milli INTEGER, pack_milli INTEGER, counted_on TEXT, '
    'reorder_days INTEGER, times_refilled INTEGER)',
  );
}

const _common =
    'id TEXT PRIMARY KEY, preset TEXT NOT NULL, title TEXT NOT NULL, '
    'service TEXT, logo_url TEXT, '
    'amount_paise INTEGER NOT NULL CHECK (amount_paise >= 0), '
    'category TEXT NOT NULL, account_id TEXT NOT NULL, '
    'remind_days INTEGER, stopped INTEGER NOT NULL DEFAULT 0, '
    'position INTEGER NOT NULL DEFAULT 0, whole TEXT';

const subscriptionsTable = 'subscriptions';
const refillsTable = 'refills';

/// The table [item] belongs in, or null for any other plan.
String? trackedTableOf(PlannerItem item) => switch (item.trackerKind) {
  null => null,
  TrackerKind.refill => refillsTable,
  _ => subscriptionsTable,
};

/// Moves tracked plans out of `planner_items`. Runs once, inside the database
/// upgrade, so either every plan moves or none does.
Future<void> moveTrackedPlans(
  DatabaseExecutor db,
  PlannerItem Function(Map<String, Object?> row) read,
) async {
  final rows = await db.query('planner_items');
  for (final (position, row) in rows.indexed) {
    final item = read(row);
    final table = trackedTableOf(item);
    if (table == null) continue;
    await db.insert(table, trackedRow(item, position));
    await db.delete('planner_items', where: 'id = ?', whereArgs: [item.id]);
  }
}

/// [position] is the place in the owner's list of plans, kept so that reading
/// the book back gives the same order.
Map<String, Object?> trackedRow(PlannerItem item, int position) {
  final payment = item.payment, stock = payment.stock;
  final row = <String, Object?>{
    'id': item.id,
    'preset': payment.preset.name,
    'title': item.title,
    'service': payment.service,
    'logo_url': payment.logoUrl,
    'amount_paise': item.amount < 0 ? 0 : item.amount,
    'category': item.note,
    'account_id': item.account,
    'remind_days': payment.remindDays,
    'stopped': item.done ? 1 : 0,
    'position': position,
    if (trackedTableOf(item) == refillsTable) ...{
      'buy_by': item.date?.toIso8601String(),
      'anchor_day': item.anchorDay,
      'unit': stock?.unit ?? '',
      'left_milli': stock?.left,
      'daily_use_milli': stock?.perDay,
      'pack_milli': stock?.pack,
      'counted_on': stock?.countedOn.toIso8601String(),
      'reorder_days': stock?.reorderDays,
      'times_refilled': stock?.refills,
    } else ...{
      'next_date': item.date?.toIso8601String(),
      'date_unknown': payment.dateUnknown ? 1 : 0,
      'interval_months': item.interval,
      'every_days': payment.everyDays,
      'anchor_day': item.anchorDay,
      'auto_pay': payment.autoPay ? 1 : 0,
      'payments_left': payment.paymentsLeft,
      'end_date': payment.endDate?.toIso8601String(),
    },
  };
  // A few plans hold more than the columns do, such as a linked split list or
  // a receipt from an older version. Those keep a whole copy beside them.
  final whole = jsonEncode(item.toJson());
  return {
    ...row,
    'whole': jsonEncode(_fromColumns(row).toJson()) == whole ? null : whole,
  };
}

PlannerItem trackedItem(Map<String, Object?> row) {
  if (row['whole'] case final String whole) {
    return PlannerItem.fromJson(jsonDecode(whole) as Map<String, dynamic>);
  }
  return _fromColumns(row);
}

PlannerItem _fromColumns(Map<String, Object?> row) {
  int? number(String key) => (row[key] as num?)?.toInt();
  DateTime? date(String key) => DateTime.tryParse((row[key] ?? '') as String);
  final counted = date('counted_on');
  return PlannerItem(
    id: row['id'] as String,
    workspace: 'me',
    type: PlanType.bill,
    title: row['title'] as String,
    amount: number('amount_paise')!,
    note: row['category'] as String,
    account: row['account_id'] as String,
    date: date('next_date') ?? date('buy_by'),
    interval: number('interval_months') ?? 0,
    anchorDay: number('anchor_day') ?? 0,
    done: number('stopped') == 1,
    payment: PlannedPayment(
      preset: PaymentPreset.values.byName(row['preset'] as String),
      everyDays: number('every_days') ?? 0,
      paymentsLeft: number('payments_left'),
      endDate: date('end_date'),
      autoPay: number('auto_pay') == 1,
      remindDays: number('remind_days'),
      dateUnknown: number('date_unknown') == 1,
      service: row['service'] as String?,
      logoUrl: row['logo_url'] as String?,
      stock: counted == null
          ? null
          : SupplyStock(
              left: number('left_milli')!,
              perDay: number('daily_use_milli')!,
              pack: number('pack_milli')!,
              countedOn: counted,
              unit: row['unit'] as String,
              reorderDays: number('reorder_days') ?? 3,
              refills: number('times_refilled') ?? 0,
            ),
    ),
  );
}
