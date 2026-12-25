part of 'reports_screen.dart';

class _CashFlowTab extends StatelessWidget {
  const _CashFlowTab(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    if (stats.transactions.isEmpty) return const _NoRecords();
    return Column(
      children: [
        _CashFlowCard(stats, key: ValueKey(('flow', stats.chartKey))),
        if (stats.shown) ...[
          _KeptCard(stats, key: ValueKey(('kept', stats.chartKey))),
          _CompareCard(stats, key: ValueKey(('compare', stats.chartKey))),
        ],
      ],
    );
  }
}

class _CashFlowCard extends StatefulWidget {
  const _CashFlowCard(this.stats, {super.key});
  final _Stats stats;

  @override
  State<_CashFlowCard> createState() => _CashFlowCardState();
}

class _CashFlowCardState extends State<_CashFlowCard> {
  int? _at;

  @override
  Widget build(BuildContext context) {
    final s = widget.stats;
    final flows = flowsIn(s.entries, s.period.buckets);
    final flow = _at == null ? s.now : flows[_at!];
    final kept = flow.income - flow.expense;
    final change = kept - (s.before.income - s.before.expense);
    final compared = s.before.incomeCount + s.before.expenseCount > 0;
    final when = _at == null ? s.periodLabel : s.slots[_at!].full;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Hero(
          kept < 0 ? 'Spent more than earned · $when' : 'Left over · $when',
          s.amount(kept.abs()),
          note: !s.shown || _at != null || !compared
              ? null
              : change == 0
              ? 'Same as ${s.beforeLabel}'
              : '${planAmount(change.abs())} ${change > 0 ? 'better' : 'worse'} '
                    'than ${s.beforeLabel}',
        ),
        _StatCard('Cash flow', 'Am I spending less than I earn?', [
          if (s.shown) ...[
            StatChart(
              slots: s.slots,
              bars: true,
              eachLabel: s.range.byMonth,
              series: [
                StatSeries('Income', ChartColors.moneyIn, [
                  for (final f in flows) f.income,
                ]),
                StatSeries('Spending', ChartColors.moneyOut, [
                  for (final f in flows) f.expense,
                ], below: true),
              ],
              selected: _at,
              onSelected: (i) => setState(() => _at = i),
            ),
            const SizedBox(height: K.s4),
          ],
          _AmountBar(
            label: 'Income',
            amount: s.amount(flow.income),
            part: s.part(flow.income, _larger(flow)),
            color: ChartColors.moneyIn,
          ),
          const SizedBox(height: K.s3),
          _AmountBar(
            label: 'Spending',
            amount: s.amount(flow.expense),
            part: s.part(flow.expense, _larger(flow)),
            color: ChartColors.moneyOut,
          ),
          if (s.shown && flow.income > 0) ...[
            const SizedBox(height: K.s2),
            _Line(
              kept < 0 ? 'Spent of your income' : 'Kept of your income',
              '${_percentOf(kept < 0 ? flow.expense : kept, flow.income)}%',
              strong: true,
              note: _at != null || s.before.income <= 0 ? null : _keptBefore(s),
            ),
          ],
        ]),
      ],
    );
  }

  static int _percentOf(int part, int whole) => (part * 100 / whole).round();

  static String _keptBefore(_Stats s) {
    final kept = s.before.income - s.before.expense;
    return kept < 0
        ? 'You spent more than you earned in ${s.beforeLabel}'
        : 'You kept ${_percentOf(kept, s.before.income)}% '
              'in ${s.beforeLabel}';
  }

  static int _larger(Flow f) => f.income > f.expense ? f.income : f.expense;
}

class _KeptCard extends StatefulWidget {
  const _KeptCard(this.stats, {super.key});
  final _Stats stats;

  @override
  State<_KeptCard> createState() => _KeptCardState();
}

class _KeptCardState extends State<_KeptCard> {
  int? _at;
  bool _total = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.stats;
    final each = [
      for (final f in flowsIn(s.entries, s.period.buckets))
        f.income - f.expense,
    ];
    final values = _total ? runningTotal(each) : each;
    final part = s.range.byMonth
        ? 'month'
        : s.range.byWeek
        ? 'week'
        : 'day';
    final kept = each.where((v) => v > 0).length;
    final over = each.where((v) => v < 0).length;
    return _StatCard('Saving trend', 'When did I save more, and when less?', [
      Segmented<bool>(
        options: {false: 'Each $part', true: 'Running total'},
        value: _total,
        onChanged: (v) => setState(() => _total = v),
      ),
      const SizedBox(height: K.s4),
      Text(
        _at == null
            ? 'You saved ${part == 'day' ? 'on' : 'in'} $kept ${kept == 1 ? part : '${part}s'} and '
                  'overspent ${part == 'day' ? 'on' : 'in'} $over.'
            : '${s.slots[_at!].full}: ${planAmount(values[_at!])}',
        style: K.bodyStrong,
      ),
      const SizedBox(height: K.s3),
      StatChart(
        slots: s.slots,
        bars: !_total,
        fromZero: true,
        eachLabel: s.range.byMonth,
        series: [
          StatSeries(
            _total ? 'Running total' : 'Left over',
            ChartColors.first,
            values,
          ),
        ],
        selected: _at,
        onSelected: (i) => setState(() => _at = i),
      ),
    ]);
  }
}

enum _Measure { flow, spending, income }

class _CompareCard extends StatefulWidget {
  const _CompareCard(this.stats, {super.key});
  final _Stats stats;

  @override
  State<_CompareCard> createState() => _CompareCardState();
}

class _CompareCardState extends State<_CompareCard> {
  int? _at;
  _Measure _measure = _Measure.spending;

  int _value(Flow f) => switch (_measure) {
    _Measure.flow => f.income - f.expense,
    _Measure.spending => f.expense,
    _Measure.income => f.income,
  };

  @override
  Widget build(BuildContext context) {
    final s = widget.stats;
    final slots = s.slots.length;
    final series = <StatSeries>[], totals = <int>[];
    for (final (name, span, color, dashed) in [
      ('Now', s.period.span, ChartColors.first, false),
      (
        s.range == StatRange.month
            ? 'Last month'
            : s.range == StatRange.year
            ? 'Year before'
            : '${s.range.label} before',
        s.period.previous,
        ChartColors.third,
        false,
      ),
      if (s.period.lastYear != null)
        ('A year ago', s.period.lastYear!, ChartColors.second, true),
    ]) {
      final whole = flowIn(s.entries, span);
      // A line at zero would claim that nothing was spent.
      if (series.isNotEmpty && whole.incomeCount + whole.expenseCount == 0) {
        continue;
      }
      series.add(
        StatSeries(
          name,
          color,
          runningTotal(flowsIn(s.entries, s.period.bucketsOf(span)).map(_value))
              .take(slots)
              .toList(),
          dashed: dashed,
        ),
      );
      totals.add(_value(whole));
    }
    return _StatCard(
      'Compared with before',
      'How am I doing against earlier times?',
      [
        Segmented<_Measure>(
          options: const {
            _Measure.spending: 'Spending',
            _Measure.income: 'Income',
            _Measure.flow: 'Left over',
          },
          value: _measure,
          onChanged: (v) => setState(() => _measure = v),
        ),
        const SizedBox(height: K.s4),
        if (series.length == 1)
          Text(
            'There are no earlier records to compare with yet.',
            style: K.body,
          )
        else ...[
          StatChart(
            slots: s.slots,
            fromZero: true,
            eachLabel: s.range.byMonth,
            series: series,
            selected: _at,
            onSelected: (i) => setState(() => _at = i),
          ),
          const SizedBox(height: K.s3),
          Text(
            _at == null ? 'By now' : 'By this point, ${s.slots[_at!].full}',
            style: K.label,
          ),
          for (final (i, line) in series.indexed)
            _Line(
              line.name,
              planAmount(
                _at != null && _at! < line.values.length
                    ? line.values[_at!]
                    : totals[i],
              ),
              color: line.color,
            ),
        ],
      ],
    );
  }
}
