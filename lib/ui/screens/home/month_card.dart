import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../../domain/month_money.dart';
import '../../common/adaptive_pair.dart';
import '../../common/animated_money.dart';
import '../../common/book_scope.dart';
import '../../common/ledger_icons.dart';
import '../../common/row_inset.dart';
import '../../theme.dart';

/// The month so far in four soft tiles: income, expenses, savings and how
/// much of the income that is.
class MonthCard extends ConsumerWidget {
  const MonthCard({super.key, this.moneySoFar});

  final MonthMoney? moneySoFar;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    if (!app.together) {
      final month = moneySoFar;
      if (month == null || !app.showBalance) return const SizedBox.shrink();
      return Padding(
        padding: EdgeInsets.symmetric(horizontal: RowInset.of(context)),
        child: Text(
          [
            'Spent ${money(month.spent)}',
            'Debt paid ${money(month.debtPaid)}',
            'Invested ${money(month.invested)}',
            'Saved ${money(month.saved)}',
            if (app.openBalanceGap == null) 'Left ${money(month.left)}',
          ].join(' · '),
          style: K.body,
        ),
      );
    }
    final s = summarize(app.transactions, app.month);
    final hidden = !app.showBalance;
    final figure = K.metric.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget text(String value) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(value, style: figure),
    );
    Widget amount(int paise) =>
        hidden ? text(K.masked) : AnimatedMoney(paise, style: figure);
    Widget tile(
      IconData icon,
      Tone tone,
      String label,
      Widget value,
      String caption,
    ) => Semantics(
      container: true,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: K.soft,
          borderRadius: BorderRadius.circular(K.rMd),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: solidTone(tone),
                    borderRadius: BorderRadius.circular(9),
                  ),
                  child: Icon(icon, size: 18, color: Colors.white),
                ),
                const SizedBox(width: K.s2),
                Flexible(child: Text(label, style: K.label)),
              ],
            ),
            const SizedBox(height: 10),
            value,
            Text(caption, style: K.small),
          ],
        ),
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdaptivePair(
          even: true,
          primary: tile(
            kindIcon(TransactionKind.income),
            K.sage,
            'Income',
            amount(s.incomePaise),
            'Money earned',
          ),
          secondary: tile(
            kindIcon(TransactionKind.expense),
            K.peach,
            'Expenses',
            amount(s.expensePaise),
            'Money spent',
          ),
        ),
        const SizedBox(height: K.s2),
        AdaptivePair(
          even: true,
          primary: tile(
            Icons.account_balance_wallet_outlined,
            K.blue,
            'Savings',
            amount(s.savedPaise),
            'Income − expenses',
          ),
          secondary: tile(
            Icons.eco_outlined,
            K.lilac,
            'Savings rate',
            text(
              s.incomePaise == 0 ? '—' : '${(s.savingsRate * 100).round()}%',
            ),
            "Of this month's income",
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(
            RowInset.of(context),
            K.s2,
            RowInset.of(context),
            0,
          ),
          child: Text(
            "Transfers and investment contributions aren't spending.",
            style: K.small,
          ),
        ),
      ],
    );
  }
}
