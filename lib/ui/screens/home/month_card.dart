import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../common/animated_money.dart';
import '../../common/book_scope.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../theme.dart';

class MonthCard extends ConsumerWidget {
  const MonthCard({super.key, this.framed = true});

  /// False when a parent [_DashCard] already provides the outer card border.
  final bool framed;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final s = summarize(app.transactions, app.month);
    final hidden = !app.showBalance;
    final figureStyle = K.metric.copyWith(
      fontFeatures: const [FontFeature.tabularFigures()],
    );
    Widget text(String value) => FittedBox(
      fit: BoxFit.scaleDown,
      alignment: Alignment.centerLeft,
      child: Text(value, style: figureStyle),
    );
    Widget v(int p) =>
        hidden ? text(K.masked) : AnimatedMoney(p, style: figureStyle);
    Widget metric(
      IconData icon,
      Tone tone,
      String label,
      Widget value,
      String caption,
    ) => Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 12, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconSquare(icon, tone: tone, size: 25, radius: K.rXs),
              const SizedBox(width: 8),
              Flexible(child: Text(label, style: K.label)),
            ],
          ),
          const SizedBox(height: 12),
          value,
          const SizedBox(height: 4),
          Text(caption, style: K.small),
        ],
      ),
    );
    final line = BorderSide(color: K.divider);
    final body = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('The month so far', style: K.h3),
                    const SizedBox(height: 2),
                    Text('Income, spending and savings', style: K.small),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: K.soft,
                  border: Border.all(color: K.border),
                  borderRadius: BorderRadius.circular(K.rXs),
                ),
                child: Text(monthYear(app.month), style: K.label),
              ),
            ],
          ),
        ),
        Container(
          decoration: BoxDecoration(border: Border(top: line)),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: metric(
                    Icons.south_west_rounded,
                    K.sage,
                    'Income',
                    v(s.incomePaise),
                    'Money earned',
                  ),
                ),
                VerticalDivider(width: 1, color: K.divider),
                Expanded(
                  child: metric(
                    Icons.north_east_rounded,
                    K.peach,
                    'Expenses',
                    v(s.expensePaise),
                    'Money spent',
                  ),
                ),
              ],
            ),
          ),
        ),
        Container(
          decoration: BoxDecoration(border: Border(top: line)),
          child: IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: metric(
                    Icons.account_balance_wallet_outlined,
                    K.blue,
                    'Savings',
                    v(s.savedPaise),
                    'Income − expenses',
                  ),
                ),
                VerticalDivider(width: 1, color: K.divider),
                Expanded(
                  child: metric(
                    Icons.eco_outlined,
                    K.lilac,
                    'Savings rate',
                    text(
                      s.incomePaise == 0
                          ? '—'
                          : '${(s.savingsRate * 100).round()}%',
                    ),
                    "Of this month's income",
                  ),
                ),
              ],
            ),
          ),
        ),
        Container(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
          decoration: BoxDecoration(border: Border(top: line)),
          child: Text(
            "Transfers and investment contributions aren't spending.",
            style: K.small,
          ),
        ),
      ],
    );
    return framed
        ? KCard(padding: EdgeInsets.zero, borderColor: K.border, child: body)
        : body;
  }
}
