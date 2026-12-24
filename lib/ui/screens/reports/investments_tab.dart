part of 'reports_screen.dart';

class _InvestmentsTab extends StatelessWidget {
  const _InvestmentsTab(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final each = s.investments.each;
    if (each.isEmpty) {
      return const EmptyState(
        icon: Icons.trending_up_rounded,
        title: 'No investments yet',
        message:
            'Add gold, a deposit, a fund or shares under Accounts to see what '
            'grows and what each one brings.',
      );
    }
    bool open(InvestmentWorth w) =>
        !w.account.archived && !s.app.isMatured(w.account);
    final waiting = [
      for (final w in each)
        if (w.waiting != null && open(w)) w,
    ];
    final stale = [
      for (final w in each)
        if (w.waiting == null && open(w) && w.staleOn(s.today)) w,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _WorthCard(s, key: ValueKey(s.chartKey)),
        if (waiting.isNotEmpty) _WaitingCard(s, waiting),
        _EachCard(s),
        _GrowthCard(s),
        _MixCard(s),
        if (stale.isNotEmpty) _StaleCard(s, stale),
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
    final growth = values[at] - putIn[at];
    return _Hero(
      'Investments · ${_at == null ? 'today' : s.slots[at].full}',
      s.amount(values[at]),
      note: !s.shown
          ? null
          : growth == 0
          ? 'Same as the money you put in'
          : '${planAmount(growth.abs())} ${growth > 0 ? 'more' : 'less'} '
                'than the ${planAmount(putIn[at])} you put in',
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

/// Valuations that were saved, but that no balance shows yet.
class _WaitingCard extends StatelessWidget {
  const _WaitingCard(this.stats, this.waiting);
  final _Stats stats;
  final List<InvestmentWorth> waiting;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    return _StatCard(
      'Newer values to use',
      'You saved these, but the balances and graphs do not count them yet.',
      [
        for (final w in waiting) ...[
          _Line(
            w.account.name,
            s.amount(w.waiting!.amount),
            note: 'Valued ${fullDate(w.waiting!.date!)}',
          ),
          const SizedBox(height: K.s2),
          RowActions(
            strong: true,
            children: [
              TextButton(
                onPressed: () {
                  final done = s.app.applyValuation(w.waiting!);
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        done
                            ? '${w.account.name} updated'
                            : 'Could not update ${w.account.name}',
                      ),
                    ),
                  );
                },
                child: Semantics(
                  label: 'Use this value for ${w.account.name}',
                  excludeSemantics: true,
                  child: const Text('Use this value'),
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Each investment's part of the whole, and of the gains and losses.
class _EachCard extends StatefulWidget {
  const _EachCard(this.stats);
  final _Stats stats;

  @override
  State<_EachCard> createState() => _EachCardState();
}

class _EachCardState extends State<_EachCard> {
  bool _growth = false;

  @override
  Widget build(BuildContext context) {
    final rows = _growth ? _byGrowth() : _byWorth();
    return _StatCard(
      'Each investment',
      _growth
          ? 'Which ones earn, and which ones lose?'
          : 'Where is most of my invested money?',
      [
        Segmented<bool>(
          options: const {false: 'Worth', true: 'Growth'},
          value: _growth,
          onChanged: (v) => setState(() => _growth = v),
        ),
        const SizedBox(height: K.s2),
        if (rows.isNotEmpty) _Rows(rows, 'investments', key: ValueKey(_growth)),
        if (_growth) ?_flat(),
        if (!_growth && rows.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: K.s3),
            child: Text('Nothing is invested now.', style: K.body),
          ),
      ],
    );
  }

  Widget _row(InvestmentWorth w, Widget child) {
    final s = widget.stats;
    return _Row(
      onTap: () => _openAccount(context, s, w.account),
      leading: AccountBadge(
        w.account,
        size: 42,
        radius: K.s3,
        color: homeAccountTileColor(w.account, s.accounts.indexOf(w.account)),
      ),
      child: child,
    );
  }

  List<Widget> _byWorth() {
    final s = widget.stats, all = s.investments;
    final held = all.each.where((w) => w.value > 0).toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return [
      for (final w in held)
        _row(
          w,
          _AmountBar(
            label: w.account.name,
            amount: s.amount(w.value),
            part: s.part(w.value, held.first.value),
            color: context.tintInk,
            note: s.shown
                ? '${_share(w.value, all.held)} of your investments, '
                      '${planAmount(w.invested)} put in'
                : null,
          ),
        ),
    ];
  }

  List<Widget> _byGrowth() {
    final s = widget.stats, all = s.investments;
    final moved = all.each.where((w) => w.growth != 0).toList()
      ..sort((a, b) => b.growth.compareTo(a.growth));
    final largest = moved.fold(
      0,
      (most, w) => w.growth.abs() > most ? w.growth.abs() : most,
    );
    return [
      for (final w in moved)
        _row(
          w,
          _ChangeBar(
            s,
            w.account.name,
            w.growth,
            largest: largest,
            note: !s.shown
                ? null
                : [
                    if (w.percent case final percent?)
                      '${percent.abs()}% ${w.growth > 0 ? 'more' : 'less'} '
                          'than you put in',
                    if (w.growth > 0 && all.gains > w.growth)
                      '${_share(w.growth, all.gains)} of all gains',
                    if (w.growth < 0 && all.losses > -w.growth)
                      '${_share(-w.growth, all.losses)} of all losses',
                    if (w.value == 0) 'closed',
                  ].join(', '),
          ),
        ),
    ];
  }

  /// Names the ones without any growth, so none seem forgotten.
  Widget? _flat() {
    final flat = widget.stats.investments.each
        .where((w) => w.growth == 0)
        .toList();
    if (flat.isEmpty) return null;
    final names = flat.take(3).map((w) => w.account.name).join(', ');
    final more = flat.length > 3 ? ' and ${flat.length - 3} more' : '';
    return Padding(
      padding: const EdgeInsets.only(top: K.s2),
      child: Text(
        'No growth recorded for $names$more. Growth comes from your '
        'valuations, and from interest and dividends kept in the account.',
        style: K.small,
      ),
    );
  }

  static String _share(int part, int whole) {
    final percent = (part * 100 / whole).round();
    return percent == 0 ? 'Under 1%' : '$percent%';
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

/// Growth is only as good as the last valuation.
class _StaleCard extends StatelessWidget {
  const _StaleCard(this.stats, this.stale);
  final _Stats stats;
  final List<InvestmentWorth> stale;

  @override
  Widget build(BuildContext context) => _StatCard(
    'Values to check',
    'Add what these are worth now to keep their growth right.',
    const [],
    strips: [
      for (final w in stale)
        MenuRow(
          icon: Icons.trending_up_rounded,
          title: w.account.name,
          subtitle: w.lastValued == null
              ? 'Not valued yet'
              : 'Last valued ${fullDate(w.lastValued!)}',
          onTap: () => pushPage(
            context,
            PlanEditor(PlanType.investment, fundingAccount: w.account),
          ),
        ),
    ],
  );
}
