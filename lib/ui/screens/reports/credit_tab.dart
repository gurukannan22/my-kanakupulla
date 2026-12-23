part of 'reports_screen.dart';

class _CreditTab extends StatelessWidget {
  const _CreditTab(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final cards = cardUse(s.app.activeAccounts, s.transactions);
    final load = debtLoad(s.app.items, s.accounts, s.transactions, s.today);
    final gold = s.app.goldLoans.fold<int>(
      0,
      (sum, g) => sum + g.recentMonthly(s.today),
    );
    if (cards.isEmpty && load.repayments.isEmpty && gold == 0) {
      return const EmptyState(
        icon: Icons.credit_card_outlined,
        title: 'No cards or loans',
        message:
            'Add a credit card, or a loan with its instalments, to see how '
            'much of your credit and income they take.',
      );
    }
    return Column(
      children: [
        if (cards.isNotEmpty) _cards(context, cards),
        if (load.repayments.isNotEmpty || gold > 0) _loans(load, gold),
      ],
    );
  }

  Widget _cards(BuildContext context, List<CardUse> cards) {
    final s = stats;
    final limited = cards.where((c) => (c.limit ?? 0) > 0).toList();
    final limit = limited.fold(0, (sum, c) => sum + c.limit!);
    final used = limited.fold(0, (sum, c) => sum + c.owed);
    final owed = cards.fold(0, (sum, c) => sum + c.owed);
    final percent = limit == 0 ? null : (used * 100 / limit).round();
    return _StatCard('Credit card use', 'How much of my limit have I used?', [
      if (percent != null && s.shown) ...[
        Center(
          child: StatRing(
            percent: percent,
            color: percent > 30 ? ChartColors.moneyOut : ChartColors.moneyIn,
            label: 'Credit limit used',
          ),
        ),
        const SizedBox(height: K.s3),
        Text(
          percent > 30
              ? 'Keeping this under 30% is usually better for your credit '
                    'score.'
              : 'Under 30%, which is usually good for your credit score.',
          textAlign: TextAlign.center,
          style: K.small,
        ),
        const SizedBox(height: K.s3),
      ],
      _Line('Owed on cards', s.amount(owed), strong: true),
      if (limit > 0) _Line('Total limit', s.amount(limit)),
      const SizedBox(height: K.s2),
      _Rows([
        for (final c in cards)
          _Row(
            onTap: () => _openAccount(context, s, c.account),
            leading: AccountBadge(c.account, size: 36),
            child: _AmountBar(
              label: c.account.name,
              amount: s.amount(c.owed),
              part: s.part(c.owed, c.limit ?? 0),
              color: ChartColors.moneyOut,
              note: (c.limit ?? 0) <= 0
                  ? 'Add its limit to see how much is used'
                  : s.shown
                  ? '${(c.owed * 100 / c.limit!).round()}% of '
                        '${planAmount(c.limit!)}'
                  : null,
            ),
          ),
      ], 'cards'),
    ]);
  }

  Widget _loans(DebtLoad load, int gold) {
    final s = stats;
    final monthly = load.monthly + gold;
    final income = load.income;
    final percent = income == null || income <= 0
        ? null
        : (monthly * 100 / income).round();
    return _StatCard('Loan payments', 'How much of my income goes to loans?', [
      if (percent != null && s.shown) ...[
        Center(
          child: StatRing(
            percent: percent,
            color: percent > 40 ? ChartColors.moneyOut : ChartColors.moneyIn,
            label: 'Income going to loans',
          ),
        ),
        const SizedBox(height: K.s3),
      ],
      _Line('Each month', s.amount(_wholeRupees(monthly)), strong: true),
      if (income == null)
        Text('Record your income to see the share it takes.', style: K.small)
      else
        _Line('Usual monthly income', s.amount(_wholeRupees(income))),
      const SizedBox(height: K.s2),
      _Rows([
        for (final r in load.repayments)
          _Row(
            child: _AmountBar(
              label: r.item.title,
              amount: s.amount(_wholeRupees(r.monthly)),
              part: s.part(r.monthly, monthly),
              color: ChartColors.moneyOut,
            ),
          ),
        if (gold > 0)
          _Row(
            child: _AmountBar(
              label: 'Gold loans',
              amount: s.amount(_wholeRupees(gold)),
              part: s.part(gold, monthly),
              color: ChartColors.moneyOut,
              note: 'Average of your recent payments',
            ),
          ),
      ], 'payments'),
    ]);
  }
}
