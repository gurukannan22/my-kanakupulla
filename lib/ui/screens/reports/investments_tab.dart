part of 'reports_screen.dart';

/// How the investments did over time. The holdings have [InvestmentsScreen].
class _InvestmentsTab extends StatelessWidget {
  const _InvestmentsTab(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final any = s.investments.each.isNotEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (any) ...[
          _WorthCard(s, key: ValueKey(s.chartKey)),
          _GrowthCard(s),
          _MixCard(s),
        ] else
          const Padding(
            padding: EdgeInsets.all(K.pad),
            child: EmptyState(
              icon: Icons.trending_up_rounded,
              title: 'No investments yet',
              message: 'Their growth shows here once you add one.',
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(K.pad, K.s4, K.pad, 0),
          child: SoftButton(
            label: 'Open Investments',
            onPressed: () =>
                pushPage(context, InvestmentsScreen(workspace: s.workspace)),
          ),
        ),
      ],
    );
  }
}

/// What the investments are worth, next to the owner's own money in them.
class _WorthCard extends StatefulWidget {
  const _WorthCard(this.stats, {super.key});
  final _Stats stats;

  @override
  State<_WorthCard> createState() => _WorthCardState();
}

class _WorthCardState extends State<_WorthCard> {
  int? _at;

  @override
  Widget build(BuildContext context) {
    final s = widget.stats;
    // The first day is the one before the chart starts.
    final values = s.investments.values.sublist(1);
    final putIn = s.investments.putIn.sublist(1);
    final at = _at ?? values.length - 1;
    final worth = _at == null
        ? s.app.investmentTotalFor(s.workspace)
        : values[at];
    final growth = worth - putIn[at];
    return _Hero(
      'Total worth · ${_at == null ? 'today' : s.slots[at].full}',
      s.amount(worth),
      note: 'Put in ${s.amount(putIn[at])} · Gain ${s.signed(growth)}',
      chart: s.shown && [...values, ...putIn].any((v) => v != 0)
          ? StatChart(
              slots: s.slots,
              height: 112,
              eachLabel: s.range.byMonth,
              series: [
                StatSeries('Worth', K.onTint, values),
                StatSeries('Money put in', K.onTint, putIn, dashed: true),
              ],
              selected: _at,
              onSelected: (i) => setState(() => _at = i),
            )
          : null,
    );
  }
}

/// Tells new money from growth in the chosen range.
class _GrowthCard extends StatelessWidget {
  const _GrowthCard(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats, all = s.investments;
    final added = all.putIn.last - all.putIn.first;
    final change = all.values.last - all.values.first;
    final growth = change - added;
    final largest = added.abs() > growth.abs() ? added.abs() : growth.abs();
    return _StatCard(
      'What changed',
      'Did my money grow ${s.during}, or did I only add more?',
      [
        _Line('Worth on ${dayMonth(s.eve)}', s.amount(all.values.first)),
        if (change == 0 && added == 0)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: K.s3),
            child: Text('Nothing changed in this time.', style: K.body),
          )
        else ...[
          const SizedBox(height: K.s3),
          _ChangeBar(
            s,
            added < 0 ? 'Money you took out' : 'Money you put in',
            added,
            largest: largest,
            color: ChartColors.first,
          ),
          const SizedBox(height: K.s4),
          _ChangeBar(
            s,
            growth < 0 ? 'Loss' : 'Growth',
            growth,
            largest: largest,
          ),
          const SizedBox(height: K.s3),
        ],
        _Line('Worth today', s.amount(all.values.last), strong: true),
      ],
    );
  }
}

/// How the whole is divided between gold, deposits and the rest.
class _MixCard extends StatelessWidget {
  const _MixCard(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats, all = s.investments;
    final sums = <InvestmentSort, int>{};
    for (final w in all.each) {
      if (w.value <= 0) continue;
      final sort = InvestmentSort.of(w.account);
      sums[sort] = (sums[sort] ?? 0) + w.value;
    }
    if (sums.length < 2) return const SizedBox.shrink();
    final colors = [ChartColors.first, ChartColors.second, ChartColors.third];
    final parts = [
      for (final sort in InvestmentSort.values)
        if (sums[sort] case final sum?)
          (sort: sort, amount: sum, color: colors[sort.index]),
    ];
    return _StatCard('Mix', 'Do I depend too much on one kind?', [
      if (s.shown) ...[
        StatStrip([for (final p in parts) (amount: p.amount, color: p.color)]),
        const SizedBox(height: K.s3),
      ],
      for (final p in parts)
        _Line(
          s.shown
              ? '${p.sort.label} ${(p.amount * 100 / all.held).round()}%'
              : p.sort.label,
          s.amount(p.amount),
          color: p.color,
        ),
    ]);
  }
}
