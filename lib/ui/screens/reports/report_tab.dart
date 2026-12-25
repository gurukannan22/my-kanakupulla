part of 'reports_screen.dart';

/// The same figures as text, so nothing depends on reading a chart.
class _ReportTab extends StatelessWidget {
  const _ReportTab(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    if (s.transactions.isEmpty) return const _NoRecords();
    final days = s.period.span.days;
    String average(int total, int count) =>
        count == 0 ? '-' : s.amount(_wholeRupees((total / count).round()));
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _StatCard('Summary', 'What do my records add up to?', [
          for (final (title, total, count, before) in [
            ('Income', s.now.income, s.now.incomeCount, s.before.income),
            ('Expenses', s.now.expense, s.now.expenseCount, s.before.expense),
          ]) ...[
            _Line(
              title,
              s.amount(total),
              strong: true,
              note: s.shown ? s.change(total, before) : null,
            ),
            _Line('Records', '$count'),
            _Line('Average a day', average(total, days)),
            _Line('Average a record', average(total, count)),
            const SizedBox(height: K.s3),
          ],
          _Line(
            'Left over',
            s.amount(s.now.income - s.now.expense),
            strong: true,
          ),
        ]),
        _book(context, 'Income by category', 'What do I earn from?', true),
        _book(context, 'Expenses by category', 'What do I pay for?', false),
        _StatCard('Month by month', null, _months()),
      ],
    );
  }

  Widget _book(
    BuildContext context,
    String title,
    String question,
    bool income,
  ) {
    final s = stats;
    final groups = groupStats(
      s.entries,
      s.period.span,
      s.period.previous,
      income: income,
    );
    if (groups.isEmpty) return const SizedBox.shrink();
    return _StatCard(title, '$question ${s.periodLabel}.', [
      _Rows([
        for (final g in groups)
          _Row(
            onTap: () => pushPage(
              context,
              CategoryRecordsScreen(
                category: g.name,
                span: s.period.span,
                when: s.periodLabel,
                accounts: s.chosen,
                income: income,
              ),
            ),
            leading: _GroupCircle(g.name),
            child: _AmountBar(
              label: _nameOf(g.name),
              amount: s.amount(g.amount),
              part: s.part(g.amount, groups.first.amount),
              color: _groupColor(context, g.name),
              note: s.shown ? s.change(g.amount, g.before) : null,
            ),
          ),
      ], 'categories'),
    ]);
  }

  List<Widget> _months() {
    final s = stats;
    final months = {
      for (final e in s.entries) DateTime(e.date.year, e.date.month),
    }.toList()..sort((a, b) => b.compareTo(a));
    return [
      for (final month in months)
        Builder(
          builder: (_) {
            final span = StatSpan(
              month,
              DateTime(month.year, month.month + 1, 0),
            );
            final flow = flowIn(s.entries, span);
            return ExpansionTile(
              key: PageStorageKey(month),
              shape: const Border(),
              collapsedShape: const Border(),
              tilePadding: EdgeInsets.zero,
              title: Text(monthYear(month)),
              subtitle: Align(
                alignment: Alignment.centerLeft,
                child: MoneyLabel(
                  'Net ${s.amount(flow.income - flow.expense)}',
                  style: K.label,
                ),
              ),
              children: [
                _Line('Income', s.amount(flow.income), strong: true),
                _Line('Expenses', s.amount(flow.expense), strong: true),
                for (final g in groupStats(s.entries, span, span))
                  _Line(_nameOf(g.name), s.amount(g.amount)),
              ],
            );
          },
        ),
    ];
  }
}
