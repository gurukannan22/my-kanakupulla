part of 'reports_screen.dart';

class _AssetsTab extends StatefulWidget {
  const _AssetsTab(this.stats);
  final _Stats stats;

  @override
  State<_AssetsTab> createState() => _AssetsTabState();
}

class _AssetsTabState extends State<_AssetsTab> {
  int? _at;

  @override
  void didUpdateWidget(_AssetsTab old) {
    super.didUpdateWidget(old);
    if (old.stats.range != widget.stats.range) _at = null;
  }

  @override
  Widget build(BuildContext context) {
    final s = widget.stats;
    if (s.accounts.isEmpty) return const _NoAccounts();
    final sheet = balanceSheet(s.accounts, recordsToday(s.transactions));
    final people = openWithPeople(s.app.debts);
    final scale = sheet.ownedTotal > sheet.owedTotal
        ? sheet.ownedTotal
        : sheet.owedTotal;
    final invested = investedPaise(sheet);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _TrendCard(
          stats: s,
          title: 'Net worth',
          accounts: s.accounts,
          at: _at,
          onAt: (i) => setState(() => _at = i),
        ),
        _StatCard('What I have and owe', 'Do I own more than I owe today?', [
          _AmountBar(
            label: 'You have',
            amount: s.amount(sheet.ownedTotal),
            part: s.part(sheet.ownedTotal, scale),
            color: ChartColors.moneyIn,
          ),
          const SizedBox(height: K.s4),
          _AmountBar(
            label: 'You owe',
            amount: s.amount(sheet.owedTotal),
            part: s.part(sheet.owedTotal, scale),
            color: ChartColors.moneyOut,
          ),
        ]),
        if (sheet.ownedTotal > 0)
          _StatCard('Invested', 'How much of what I have is invested?', [
            if (s.shown)
              _Share(
                (invested * 100 / sheet.ownedTotal).round(),
                s.amount(invested),
                'Gold, deposits and investments',
              ),
            _Line('Gold, deposits and investments', s.amount(invested)),
            _Line('Everything else', s.amount(sheet.ownedTotal - invested)),
          ]),
        ..._groups('What you have', sheet.owned, ChartColors.moneyIn),
        ..._groups('What you owe', sheet.owed, ChartColors.moneyOut),
        if (people.toGet > 0 || people.toPay > 0) ...[
          _StatCard('Between people', 'Not counted in your net worth.', [
            for (final (label, value) in [
              ('To get back', people.toGet),
              ('To pay back', people.toPay),
            ])
              if (value > 0)
                PressInk(
                  onTap: () => pushPage(context, const DebtsScreen()),
                  child: _Line(label, s.amount(value)),
                ),
          ]),
        ],
      ],
    );
  }

  List<Widget> _groups(String title, List<WorthGroup> groups, Color color) {
    if (groups.isEmpty) return const [];
    final s = widget.stats;
    return [
      _StatCard(title, null, [
        for (final g in groups)
          ExpansionTile(
            key: PageStorageKey('$title ${g.label}'),
            shape: const Border(),
            collapsedShape: const Border(),
            tilePadding: EdgeInsets.zero,
            title: _AmountBar(
              label: g.label,
              amount: s.amount(g.amount),
              part: s.part(g.amount, groups.first.amount),
              color: color,
            ),
            children: [
              for (final a in g.accounts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: _AccountStrip(s, a.account, a.amount),
                ),
            ],
          ),
      ]),
    ];
  }
}
