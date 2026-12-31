import 'package:flutter/material.dart';

import '../../../application/app_controller.dart';
import '../../../domain/debt.dart';
import '../../common/confirm_removal.dart';
import '../../common/deposit_fields.dart' show depositRateText;
import '../../common/full_date.dart';
import '../../common/undo_snack.dart';

/// Asks, deletes the debt and offers to bring it back. Its records stay in
/// the book, so the question says so. Returns whether it was deleted.
Future<bool> deleteDebtFlow(
  BuildContext context,
  AppController app,
  Debt debt,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final records = app.recordsForDebt(debt).length;
  final confirmed = await confirmRemoval(
    context,
    title: 'Delete the debt with ${debt.person}?',
    message: switch (records) {
      0 => 'It has no linked records, so no balance changes.',
      1 => 'Its 1 linked record stays in Records, and balances stay as they are. Delete that record too if the money never moved.',
      _ =>
        'Its $records linked records stay in Records, and balances stay as they are. Delete those too if the money never moved.',
    },
  );
  if (!confirmed || !context.mounted) return false;
  app.deleteDebt(debt);
  showUndo(messenger, 'Debt deleted.', () => app.addDebt(debt));
  return true;
}

/// Closes the debt without a repayment and offers to take it back.
void forgiveDebtFlow(BuildContext context, AppController app, Debt debt) {
  app.forgiveDebt(debt);
  showUndo(
    ScaffoldMessenger.of(context),
    debt.kind == DebtKind.lent
        ? 'Forgiven. ${debt.person} owes you nothing now.'
        : 'Marked as forgiven. You owe ${debt.person} nothing now.',
    () {
      final closed = app.debts.where((d) => d.id == debt.id).firstOrNull;
      if (closed != null) app.reopenDebt(closed);
    },
  );
}

/// When a debt is due, in words, and whether that day has passed.
({String text, bool overdue})? debtDue(Debt debt, DateTime now) {
  final due = debt.dueDate;
  if (due == null || debt.isClosed) return null;
  final days = DateUtils.dateOnly(due)
      .difference(DateUtils.dateOnly(now))
      .inDays;
  final date = fullDate(due);
  return switch (days) {
    < 0 => (text: 'Overdue since $date', overdue: true),
    0 => (text: 'Due today', overdue: false),
    1 => (text: 'Due tomorrow', overdue: false),
    _ => (text: 'Due $date', overdue: false),
  };
}

extension DebtWords on Debt {
  /// The rate, such as "2% per month", or null without interest.
  String? get rateLabel => switch (interest) {
    final terms? => '${depositRateText(terms.rateBps)}% ${terms.per.label}',
    null => null,
  };

  /// Who owes whom, such as "Karthik owes me".
  String get sentence =>
      kind == DebtKind.lent ? '$person owes me' : 'I owe $person';
}
