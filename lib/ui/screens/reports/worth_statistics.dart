part of 'reports_screen.dart';

class _WorthStatistics extends ConsumerStatefulWidget {
  const _WorthStatistics({required this.count, required this.onCount});
  final int count;
  final ValueChanged<int> onCount;

  @override
  ConsumerState<_WorthStatistics> createState() => _WorthStatisticsState();
}

class _WorthStatisticsState extends ConsumerState<_WorthStatistics> {
  int? _point;

  @override
  void didUpdateWidget(_WorthStatistics old) {
    super.didUpdateWidget(old);
    if (old.count != widget.count) _point = null;
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final accounts = app.accounts;
    final transactions = app.transactions;
    if (accounts.isEmpty) {
      return const EmptyState(
        icon: Icons.account_balance_outlined,
        title: 'No accounts yet',
        message: 'Add an account to see what you have and what you owe.',
      );
    }
    String amount(int paise) => app.showBalance ? planAmount(paise) : K.masked;
    final points = netWorthSeries(
      accounts,
      transactions,
      DateTime.now(),
      count: widget.count,
    );
    final selected = _point ?? points.length - 1;
    final point = points[selected];
    final change = selected == 0 ? 0 : point.worth - points[selected - 1].worth;
    final sheet = balanceSheet(accounts, transactions);
    final people = openWithPeople(app.debts);
    final scale = sheet.ownedTotal > sheet.owedTotal
        ? sheet.ownedTotal
        : sheet.owedTotal;
    double part(int value) => app.showBalance && scale > 0 ? value / scale : 0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                selected == points.length - 1
                    ? 'Net worth today'
                    : 'Net worth at the end of ${monthYear(point.month)}',
                style: K.label,
              ),
              const SizedBox(height: K.s1),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: MoneyLabel(amount(point.worth), style: K.h1),
              ),
              if (app.showBalance) ...[
                if (selected > 0) ...[
                  const SizedBox(height: K.s1),
                  Text(
                    change == 0
                        ? 'No change in the month'
                        : '${planAmount(change.abs())} '
                              '${change > 0 ? 'up' : 'down'} in the month',
                    style: K.small,
                  ),
                ],
                const SizedBox(height: K.s4),
                WorthChart(
                  points: points,
                  selected: selected,
                  onSelected: (i) => setState(() => _point = i),
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: _RangeButton(
                    count: widget.count,
                    onCount: widget.onCount,
                  ),
                ),
              ] else ...[
                const SizedBox(height: K.s3),
                const _HiddenAmounts(),
              ],
            ],
          ),
        ),
        const SizedBox(height: K.s6),
        const SectionTitle('Today'),
        const SizedBox(height: K.s3),
        KCard(
          child: Column(
            children: [
              _AmountBar(
                label: 'You have',
                amount: amount(sheet.ownedTotal),
                part: part(sheet.ownedTotal),
                color: ChartColors.moneyIn,
              ),
              const SizedBox(height: K.s4),
              _AmountBar(
                label: 'You owe',
                amount: amount(sheet.owedTotal),
                part: part(sheet.owedTotal),
                color: ChartColors.moneyOut,
              ),
            ],
          ),
        ),
        ..._groups('What you have', sheet.owned, ChartColors.moneyIn, amount),
        ..._groups('What you owe', sheet.owed, ChartColors.moneyOut, amount),
        if (people.toGet > 0 || people.toPay > 0) ...[
          const SizedBox(height: K.s6),
          const SectionTitle(
            'Between people',
            subtitle: 'Not counted in your net worth.',
          ),
          const SizedBox(height: K.s3),
          KCard(
            padding: const EdgeInsets.symmetric(vertical: K.s1),
            child: Column(
              children: [
                for (final (label, value) in [
                  ('To get back', people.toGet),
                  ('To pay back', people.toPay),
                ])
                  if (value > 0)
                    ListTile(
                      title: AdaptivePair(
                        primary: Text(label),
                        secondary: MoneyLabel(amount(value)),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => pushPage(context, const DebtsScreen()),
                    ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _groups(
    String title,
    List<WorthGroup> groups,
    Color color,
    String Function(int) amount,
  ) {
    if (groups.isEmpty) return const [];
    final app = ref.read(bookControllerProvider);
    return [
      const SizedBox(height: K.s6),
      SectionTitle(title),
      const SizedBox(height: K.s3),
      KCard(
        padding: const EdgeInsets.symmetric(vertical: K.s1),
        child: Column(
          children: [
            for (final g in groups)
              ExpansionTile(
                key: PageStorageKey('$title ${g.label}'),
                shape: const Border(),
                title: _AmountBar(
                  label: g.label,
                  amount: amount(g.amount),
                  part: app.showBalance ? g.amount / groups.first.amount : 0,
                  color: color,
                ),
                children: [
                  for (final s in g.accounts)
                    ListTile(
                      title: AdaptivePair(
                        primary: Text(s.account.name),
                        secondary: MoneyLabel(amount(s.amount)),
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () => pushPage(
                        context,
                        AccountDetailScreen(
                          accountId: s.account.id,
                          workspaceId: app.workspace,
                        ),
                      ),
                    ),
                ],
              ),
          ],
        ),
      ),
    ];
  }
}
