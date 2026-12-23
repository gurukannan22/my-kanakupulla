part of 'reports_screen.dart';

class _BalanceTab extends StatelessWidget {
  const _BalanceTab(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    if (s.accounts.isEmpty) return const _NoAccounts();
    final held = <AccountShare>[], owed = <AccountShare>[];
    for (final a in s.accounts) {
      if (!s.counts(a) || !(isSpendable(a) || a.icon == 'card')) continue;
      final balance = accountBalance(a, s.transactions);
      if (balance < 0) {
        owed.add((account: a, amount: -balance));
      } else if (balance > 0) {
        held.add((account: a, amount: balance));
      }
    }
    for (final list in [held, owed]) {
      list.sort((a, b) => b.amount.compareTo(a.amount));
    }
    return Column(
      children: [
        _BalanceCard(stats, key: ValueKey(stats.chartKey)),
        _StatCard('Balance by account', 'Where do I keep most of my money?', [
          if (held.isEmpty)
            Text('No bank account or cash with money in it.', style: K.body)
          else
            _Rows(_bars(context, held, ChartColors.moneyIn), 'accounts'),
          if (owed.isNotEmpty) ...[
            const SizedBox(height: K.s3),
            Text('Owed on cards and overdrawn accounts', style: K.label),
            _Rows(_bars(context, owed, ChartColors.moneyOut), 'accounts'),
          ],
        ]),
      ],
    );
  }

  List<Widget> _bars(
    BuildContext context,
    List<AccountShare> shares,
    Color color,
  ) => [
    for (final a in shares)
      _Row(
        onTap: () => _openAccount(context, stats, a.account),
        leading: AccountBadge(a.account, size: 36),
        child: _AmountBar(
          label: a.account.name,
          amount: stats.amount(a.amount),
          part: stats.part(a.amount, shares.first.amount),
          color: color,
        ),
      ),
  ];
}

void _openAccount(BuildContext context, _Stats s, LedgerAccount a) => pushPage(
  context,
  AccountDetailScreen(accountId: a.id, workspaceId: s.app.workspace),
);

class _NoAccounts extends StatelessWidget {
  const _NoAccounts();

  @override
  Widget build(BuildContext context) => const EmptyState(
    icon: Icons.account_balance_outlined,
    title: 'No accounts yet',
    message: 'Add an account to see what you have and what you owe.',
  );
}

class _BalanceCard extends StatefulWidget {
  const _BalanceCard(this.stats, {super.key});
  final _Stats stats;

  @override
  State<_BalanceCard> createState() => _BalanceCardState();
}

class _BalanceCardState extends State<_BalanceCard> {
  int? _at;

  @override
  Widget build(BuildContext context) {
    final s = widget.stats;
    final accounts = s.accounts
        .where((a) => isSpendable(a) && s.counts(a))
        .toList();
    const question = 'Do I have more money than before?';
    if (accounts.isEmpty) {
      return _StatCard('Bank and cash', question, [
        Text(
          'Choose or add a bank account or cash to see this.',
          style: K.body,
        ),
      ]);
    }
    return _TrendCard(
      stats: s,
      title: 'Bank and cash',
      question: question,
      accounts: accounts,
      color: ChartColors.first,
      at: _at,
      onAt: (i) => setState(() => _at = i),
    );
  }
}

/// What some accounts held together over the chosen range.
class _TrendCard extends StatelessWidget {
  const _TrendCard({
    required this.stats,
    required this.title,
    required this.question,
    required this.accounts,
    required this.color,
    required this.at,
    required this.onAt,
  });
  final _Stats stats;
  final String title, question;
  final List<LedgerAccount> accounts;
  final Color color;
  final int? at;
  final ValueChanged<int?> onAt;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final start = s.period.span.start;
    final eve = DateTime(start.year, start.month, start.day - 1);
    final all = balancesAt(accounts, s.transactions, [
      StatSpan(eve, eve),
      ...s.period.buckets,
    ]);
    final before = all.first, values = all.sublist(1);
    final value = values[at ?? values.length - 1];
    final change = value - before;
    return _StatCard(title, question, [
      _Headline(
        at == null ? 'Today' : s.slots[at!].full,
        s.amount(value),
        note: !s.shown
            ? null
            : change == 0
            ? 'Same as on ${dayMonth(eve)}'
            : '${planAmount(change.abs())} ${change > 0 ? 'more' : 'less'} '
                  'than on ${dayMonth(eve)}',
      ),
      if (s.shown && values.any((v) => v != 0))
        StatChart(
          slots: s.slots,
          eachLabel: s.range.byMonth,
          series: [StatSeries(title, color, values)],
          selected: at,
          onSelected: onAt,
        ),
    ]);
  }
}
