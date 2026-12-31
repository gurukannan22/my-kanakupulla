import 'package:flutter/material.dart';

import '../../domain/ledger.dart';
import '../theme.dart';
import 'ledger_icons.dart';

String recordTypeLabel(LedgerTransaction t) =>
    t.balanceAdjustmentPaise == null ? kindLabel(t.kind) : 'Adjustment';

String signedAmount(LedgerTransaction t) {
  final adjustment = t.balanceAdjustmentPaise;
  if (adjustment != null) {
    return money(adjustment, signed: true, showPaise: true);
  }
  if (t.refundOf != null) return money(t.amountPaise, signed: true);
  return switch (t.kind) {
    TransactionKind.income ||
    TransactionKind.repayment => money(t.amountPaise, signed: true),
    TransactionKind.expense => money(t.postings.isEmpty ? 0 : -t.amountPaise),
    TransactionKind.transfer => money(t.amountPaise),
  };
}

/// The record's effect in paise: positive for money in, negative for out.
int recordSignedPaise(LedgerTransaction t) {
  final adjustment = t.balanceAdjustmentPaise;
  if (adjustment != null) return adjustment;
  if (t.refundOf != null) return t.amountPaise;
  return switch (t.kind) {
    TransactionKind.income || TransactionKind.repayment => t.amountPaise,
    TransactionKind.expense => t.postings.isEmpty ? 0 : -t.amountPaise,
    TransactionKind.transfer => 0,
  };
}

/// ↗ for money out, ↙ for money in, both ways for a transfer.
IconData? recordArrow(LedgerTransaction t) {
  if (t.balanceAdjustmentPaise != null) return null;
  if (t.kind == TransactionKind.transfer) return kindIcon(t.kind);
  final signed = recordSignedPaise(t);
  if (signed > 0) return kindIcon(TransactionKind.income);
  return signed < 0 ? kindIcon(TransactionKind.expense) : null;
}

/// The record's heading: its category, or what kind of record it is.
String recordHeading(LedgerTransaction t) {
  if (t.isValuation) return 'Valuation change';
  if (t.balanceAdjustmentPaise != null) return 'Balance adjustment';
  if (t.refundOf != null) return 'Refund';
  if (t.kind == TransactionKind.transfer) return 'Transfer';
  return t.category.trim().isEmpty ? kindLabel(t.kind) : t.category;
}

/// Which account the record touched; "From → To" for transfers.
String recordRoute(LedgerTransaction t, Map<String, String> names) {
  String? name(Posting p) => t.isOutside && p.accountId == outsideAccountId
      ? 'Outside'
      : names[p.accountId];
  if (t.kind == TransactionKind.transfer && t.balanceAdjustmentPaise == null) {
    final from = t.postings.where((p) => p.amountPaise < 0).map(name).nonNulls;
    final to = t.postings.where((p) => p.amountPaise > 0).map(name).nonNulls;
    if (from.isNotEmpty && to.isNotEmpty) return '${from.first} → ${to.first}';
  }
  final own = t.postings.map(name).nonNulls;
  if (own.isNotEmpty) return own.first;
  return t.accountLabel;
}

/// Green for money in (income, refunds, positive adjustments), blue for
/// transfers and red for money out.
Color recordAmountColor(LedgerTransaction t) {
  if (t.kind == TransactionKind.transfer && t.balanceAdjustmentPaise == null) {
    return K.transfer;
  }
  final signed = recordSignedPaise(t);
  if (signed > 0) return K.positive;
  return signed < 0 ? K.negative : K.text;
}

/// The records a list of spending, income and transfers shows. An investment's
/// value updates move no money, so they stay on the investment's own page.
List<LedgerTransaction> listedRecords(List<LedgerTransaction> records) =>
    records.any((t) => t.isValuation)
    ? [
        for (final t in records)
          if (!t.isValuation) t,
      ]
    : records;

/// "1:24 PM", or null when only the day is known: a statement row and a
/// planned payment are saved at midnight.
String? recordTime(BuildContext context, LedgerTransaction t) {
  final at = t.date.toLocal();
  return at.hour == 0 && at.minute == 0 && at.second == 0
      ? null
      : TimeOfDay.fromDateTime(at).format(context);
}

/// Balance of [account] after each record that touches it, newest first,
/// the way a passbook shows it. Records shows it when filtered to that
/// account.
Map<String, int> balancesAfter(
  LedgerAccount account,
  Iterable<LedgerTransaction> transactions,
) => combinedBalancesAfter([account], transactions);

/// Combined balance of [accounts] after each record that touches one of
/// them, newest first. The unfiltered Records list uses it for every bank
/// account together; investments, cards, loans and cash stay out.
Map<String, int> combinedBalancesAfter(
  Iterable<LedgerAccount> accounts,
  Iterable<LedgerTransaction> transactions,
) {
  final ids = {for (final a in accounts) a.id};
  // Newest first; records on the same date keep their list order, so each
  // row's balance lines up with the row above it.
  final given = transactions.toList();
  final position = {for (var i = 0; i < given.length; i++) given[i]: i};
  final ordered = [...given]
    ..sort((a, b) {
      final byDate = b.date.compareTo(a.date);
      return byDate != 0 ? byDate : position[a]!.compareTo(position[b]!);
    });
  var running = accounts.fold<int>(
    0,
    (sum, a) => sum + accountBalance(a, transactions),
  );
  final result = <String, int>{};
  for (final t in ordered) {
    if (t.postings.every((p) => !ids.contains(p.accountId))) continue;
    result[t.id] = running;
    running -= t.postings
        .where((p) => ids.contains(p.accountId))
        .fold<int>(0, (sum, p) => sum + p.amountPaise);
  }
  return result;
}
