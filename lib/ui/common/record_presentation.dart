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
    TransactionKind.income => money(t.amountPaise, signed: true),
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
    TransactionKind.income => t.amountPaise,
    TransactionKind.expense => t.postings.isEmpty ? 0 : -t.amountPaise,
    TransactionKind.transfer => 0,
  };
}

/// The record's heading: its category, or what kind of record it is.
String recordHeading(LedgerTransaction t) {
  if (t.balanceAdjustmentPaise != null) return 'Balance adjustment';
  if (t.refundOf != null) return 'Refund';
  if (t.kind == TransactionKind.transfer) return 'Transfer';
  return t.category.trim().isEmpty ? kindLabel(t.kind) : t.category;
}

/// Which account the record touched; "From → To" for transfers.
String recordRoute(LedgerTransaction t, Map<String, String> names) {
  String? name(Posting p) => names[p.accountId];
  if (t.kind == TransactionKind.transfer && t.balanceAdjustmentPaise == null) {
    final from = t.postings.where((p) => p.amountPaise < 0).map(name).nonNulls;
    final to = t.postings.where((p) => p.amountPaise > 0).map(name).nonNulls;
    if (from.isNotEmpty && to.isNotEmpty) return '${from.first} → ${to.first}';
  }
  final own = t.postings.map(name).nonNulls;
  if (own.isNotEmpty) return own.first;
  return t.accountLabel;
}

/// Green for credited amounts (income, refunds, positive adjustments),
/// red for debited amounts (expenses, negative adjustments), and blue for
/// transfers.
Color recordAmountColor(LedgerTransaction t) {
  if (t.kind == TransactionKind.transfer && t.balanceAdjustmentPaise == null) {
    return K.transfer;
  }
  final signed = recordSignedPaise(t);
  if (signed > 0) return K.positive;
  if (signed < 0) return K.destructive;
  return K.text;
}

/// Running total of every account after each record, newest first.
Map<String, int> balancesAfter(
  Iterable<LedgerAccount> accounts,
  Iterable<LedgerTransaction> transactions,
) {
  final ids = {
    for (final a in accounts)
      if (a.isFinancialAccount) a.id,
  };
  final ordered = transactions.toList()
    ..sort((a, b) => b.date.compareTo(a.date));
  var running = netWorth(accounts, transactions);
  final result = <String, int>{};
  for (final t in ordered) {
    result[t.id] = running;
    for (final p in t.postings) {
      if (ids.contains(p.accountId)) running -= p.amountPaise;
    }
  }
  return result;
}
