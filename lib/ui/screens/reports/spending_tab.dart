part of 'reports_screen.dart';

class _SpendingTab extends StatelessWidget {
  const _SpendingTab(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    if (stats.transactions.isEmpty) return const _NoRecords();
    return Column(
      children: [
        _SpendingCard(stats, key: ValueKey(stats.chartKey)),
        if (stats.now.expense > 0) _NeedCard(stats),
      ],
    );
  }
}

class _NoRecords extends StatelessWidget {
  const _NoRecords();

  @override
  Widget build(BuildContext context) => const EmptyState(
    icon: Icons.bar_chart_rounded,
    title: 'No records yet',
    message: 'Add an income or expense to see your first chart.',
  );
}

class _SpendingCard extends StatefulWidget {
  const _SpendingCard(this.stats, {super.key});
  final _Stats stats;

  @override
  State<_SpendingCard> createState() => _SpendingCardState();
}

class _SpendingCardState extends State<_SpendingCard> {
  int? _at;
  bool _labels = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.stats;
    final spans = s.period.buckets;
    final span = _at == null ? s.period.span : spans[_at!];
    final when = _at == null ? s.periodLabel : s.slots[_at!].full;
    final total = flowIn(s.entries, span).expense;
    final groups = groupStats(
      s.entries,
      span,
      s.period.previous,
      byLabel: _labels,
    );
    final largest = groups.isEmpty ? 0 : groups.first.amount;
    final usual = s.chosen != null
        ? null
        : usualMonthlySpending(
            monthlySeries(s.transactions, s.today, count: 6),
            s.today,
          );
    final unit = s.shown && s.now.expenseCount > 0;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Hero(
          'Spent · $when',
          s.amount(total),
          note: !s.shown || _at != null
              ? null
              : s.change(total, s.before.expense),
          chart: !unit
              ? null
              : StatChart(
                  slots: s.slots,
                  bars: true,
                  height: 112,
                  eachLabel: s.range.byMonth,
                  series: [
                    StatSeries('Spent', K.onTint, [
                      for (final f in flowsIn(s.entries, spans)) f.expense,
                    ]),
                  ],
                  selected: _at,
                  onSelected: (i) => setState(() => _at = i),
                ),
        ),
        _StatCard('Spending', 'Where does my money go?', [
          if (unit)
            Text(
              [
                _at == null
                    ? 'Tap a bar to see only that time.'
                    : 'Tap it again to see the whole period.',
                if (usual != null)
                  'You usually spend about ${money(_wholeRupees(usual))} a month.',
              ].join(' '),
              style: K.small,
            ),
          const SizedBox(height: K.s3),
          Segmented<bool>(
            options: const {false: 'Categories', true: 'Labels'},
            value: _labels,
            onChanged: (v) => setState(() => _labels = v),
          ),
          const SizedBox(height: K.s2),
          if (groups.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: K.s3),
              child: Text('Nothing spent in this time.', style: K.body),
            )
          else
            _Rows(key: ValueKey((_labels, _at)), [
              for (final g in groups)
                _Row(
                  onTap: () => pushPage(
                    context,
                    CategoryRecordsScreen(
                      category: g.name,
                      span: span,
                      when: when,
                      accounts: s.chosen,
                      byLabel: _labels,
                    ),
                  ),
                  leading: _GroupCircle(g.name, byLabel: _labels),
                  child: _AmountBar(
                    label: _nameOf(g.name, byLabel: _labels),
                    amount: s.amount(g.amount),
                    part: s.part(g.amount, largest),
                    color: _groupColor(g.name, byLabel: _labels),
                    note: s.shown ? _note(s, g, total) : null,
                  ),
                ),
            ], _labels ? 'labels' : 'categories'),
        ]),
      ],
    );
  }

  String _note(_Stats s, GroupStat g, int total) {
    final share = total > 0 && g.amount > 0
        ? '${(g.amount * 100 / total).round()}% of spending'
        : 'Paid back to you';
    if (_at != null) return share;
    final change = g.amount - g.before;
    if (g.before <= 0) return '$share, new in this time';
    if (change == 0) return '$share, same as before';
    return '$share, ${planAmount(change.abs())} '
        '${change > 0 ? 'more' : 'less'}';
  }
}

/// Whole rupees for figures that are only typical.
int _wholeRupees(int paise) => (paise / 100).round() * 100;

class _NeedCard extends StatelessWidget {
  const _NeedCard(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final sums = <SpendingNeed?, int>{};
    final names = <SpendingNeed?, List<String>>{};
    for (final g in groupStats(s.entries, s.period.span, s.period.previous)) {
      if (g.amount <= 0) continue;
      final need = spendingNeed(g.name);
      sums[need] = (sums[need] ?? 0) + g.amount;
      (names[need] ??= []).add(_nameOf(g.name));
    }
    final total = sums.values.fold(0, (a, b) => a + b);
    if (total == 0) return const SizedBox.shrink();
    Color color(SpendingNeed? need) => switch (need) {
      SpendingNeed.must => ChartColors.first,
      SpendingNeed.need => ChartColors.first.withValues(alpha: .6),
      SpendingNeed.want => ChartColors.first.withValues(alpha: .3),
      null => K.track,
    };
    const order = [...SpendingNeed.values, null];
    return _StatCard('Must, need or want', 'How much of it could I cut?', [
      if (s.shown) ...[
        StatStrip([
          for (final need in order)
            (amount: sums[need] ?? 0, color: color(need)),
        ]),
        const SizedBox(height: K.s3),
      ],
      for (final need in order)
        if (sums[need] != null)
          _Line(
            s.shown
                ? '${need?.label ?? 'Not sorted'} '
                      '${(sums[need]! * 100 / total).round()}%'
                : need?.label ?? 'Not sorted',
            s.amount(sums[need]!),
            color: color(need),
            note:
                '${need == null ? 'Categories of your own' : need.meaning}: '
                '${names[need]!.take(4).join(', ')}'
                '${names[need]!.length > 4 ? ' and ${names[need]!.length - 4} more' : ''}',
          ),
    ]);
  }
}
