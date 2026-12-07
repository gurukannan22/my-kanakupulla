import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../common/adaptive_pair.dart';
import '../../common/book_scope.dart';
import '../../common/money_label.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../planner/plan_presentation.dart';

part 'report_value.dart';

class ReportsScreen extends ConsumerWidget {
  const ReportsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    String amount(int paise) => app.showBalance ? planAmount(paise) : '₹ ••••';
    final transactions = app.transactions;
    final shares = expenseShares(transactions);
    final expenseCategory = expenseCategories(transactions);
    final months = {
      for (final t in transactions) DateTime(t.date.year, t.date.month),
    }.toList()..sort((a, b) => b.compareTo(a));
    return SubPage(
      eyebrow: 'Reports',
      title: 'Monthly cash flow',
      children: [
        Builder(
          builder: (_) {
            final now = DateUtils.dateOnly(DateTime.now()),
                end = DateTime(now.year, now.month, now.day + 30);
            var due = 0;
            for (final bill in app.items.where(
              (i) => i.type == PlanType.bill && !i.done && i.date != null,
            )) {
              var d = bill.date!;
              final anchor = bill.anchorDay == 0 ? d.day : bill.anchorDay;
              var steps = 0;
              while (!d.isAfter(end) && steps < 120) {
                steps++;
                due += bill.amount;
                if (!bill.repeats || bill.interval <= 0) break;
                d = nextMonth(d, bill.interval, anchor);
              }
            }
            final cash = app.accounts
                .where((a) => ['bank', 'cash'].contains(a.icon))
                .fold<int>(
                  0,
                  (sum, a) => sum + accountBalance(a, transactions),
                );
            return ListTile(
              title: const Text('Cash after upcoming bills'),
              subtitle: AdaptivePair(
                primary: const Text('Next 30 days, including overdue bills'),
                secondary: MoneyLabel(amount(cash - due)),
              ),
            );
          },
        ),
        if (months.isEmpty)
          const Text('Add an income or expense to see your first report.'),
        for (final month in months)
          Builder(
            builder: (_) {
              final summary = summarize(transactions, month);
              final categories = <String, int>{};
              for (final t in transactions.where(
                (t) =>
                    t.date.year == month.year &&
                    t.date.month == month.month &&
                    t.kind == TransactionKind.expense,
              )) {
                categories.update(
                  expenseCategory[t]!,
                  (v) => v + (shares[t] ?? 0),
                  ifAbsent: () => (shares[t] ?? 0),
                );
              }
              return Card(
                child: ExpansionTile(
                  title: Text(monthYear(month)),
                  subtitle: Align(
                    alignment: Alignment.centerLeft,
                    child: MoneyLabel(
                      'Net ${amount(summary.savedPaise)}',
                      style: K.label,
                    ),
                  ),
                  children: [
                    _ReportValue('Income', amount(summary.incomePaise)),
                    _ReportValue('Expenses', amount(summary.expensePaise)),
                    for (final e in categories.entries)
                      _ReportValue(
                        e.key.isEmpty ? 'Other' : e.key,
                        amount(e.value),
                      ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}
