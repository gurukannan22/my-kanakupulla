part of 'reports_screen.dart';

const _ahead = 30;

class _OutlookTab extends StatelessWidget {
  const _OutlookTab(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    if (s.accounts.isEmpty) return const _NoAccounts();
    final due = duePayments(
      s.app.items,
      DateTime(s.today.year, s.today.month, s.today.day + _ahead),
    );
    final tracked = trackerTotals(s.app.items);
    return Column(
      children: [
        _ForecastCard(s),
        _DueCard(s, due),
        if (due.isNotEmpty) _DueCategoriesCard(s, due),
        KCard(
          padding: const EdgeInsets.symmetric(vertical: K.s1),
          child: ListTile(
            title: const Text('Subscriptions and refills'),
            subtitle: tracked.count == 0
                ? const Text('See what renews, runs out or charges you.')
                : AdaptivePair(
                    primary: Text('${tracked.count} tracked, each month'),
                    secondary: MoneyLabel(
                      s.amount(_wholeRupees(tracked.monthly)),
                    ),
                  ),
            trailing: const Icon(Icons.chevron_right_rounded),
            onTap: () => pushPage(context, const TrackersScreen()),
          ),
        ),
      ],
    );
  }
}

class _ForecastCard extends StatefulWidget {
  const _ForecastCard(this.stats);
  final _Stats stats;

  @override
  State<_ForecastCard> createState() => _ForecastCardState();
}

class _ForecastCardState extends State<_ForecastCard> {
  int? _at;

  @override
  Widget build(BuildContext context) {
    final s = widget.stats;
    final f = cashForecast(
      accounts: s.accounts,
      transactions: s.transactions,
      items: s.app.items,
      plannedRecords: s.app.plannedRecordIds,
      today: s.today,
      length: _ahead,
    );
    final lowest = f.lowest;
    final day = f.days[_at ?? f.days.length - 1];
    return _StatCard(
      'Balance forecast',
      'Will I have enough money for my payments?',
      [
        _Headline(
          'Expected in bank and cash on ${dayMonth(day.day)}',
          s.amount(_wholeRupees(day.balance)),
        ),
        if (s.shown && f.days.any((d) => d.balance != 0)) ...[
          StatChart(
            slots: [
              for (final d in f.days)
                (short: dayMonth(d.day), tiny: null, full: dayMonth(d.day)),
            ],
            series: [
              StatSeries('Expected balance', ChartColors.first, [
                for (final d in f.days) d.balance,
              ]),
            ],
            selected: _at,
            onSelected: (i) => setState(() => _at = i),
          ),
          const SizedBox(height: K.s3),
          if (lowest.balance < 0)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.warning_amber_rounded,
                  size: 20,
                  color: K.destructive,
                ),
                const SizedBox(width: K.s2),
                Expanded(
                  child: Text(
                    'You may be short by '
                    '${money(_wholeRupees(-lowest.balance))} '
                    'on ${dayMonth(lowest.day)}.',
                    style: K.bodyStrong,
                  ),
                ),
              ],
            )
          else
            Text(
              'Lowest point: ${money(_wholeRupees(lowest.balance))} '
              'on ${dayMonth(lowest.day)}.',
              style: K.bodyStrong,
            ),
          const SizedBox(height: K.s2),
        ],
        _Line('You have now', s.amount(f.start)),
        _Line('Planned payments', s.amount(-f.planned)),
        if (f.everyday != null)
          _Line(
            'Usual everyday spending',
            s.amount(-_wholeRupees(f.everyday!)),
            note: 'Estimated from your last 90 days',
          ),
        if (f.income != null)
          _Line(
            'Usual income',
            s.amount(_wholeRupees(f.income!)),
            note: 'Expected around ${dayMonth(f.incomeOn!)}',
          ),
        Divider(color: K.divider, height: K.s4),
        _Line(
          'Left on ${dayMonth(f.days.last.day)}',
          s.amount(_wholeRupees(f.end)),
          strong: true,
        ),
        if (f.everyday == null || f.income == null)
          Text(
            'Not counted yet: ${[if (f.everyday == null) 'everyday spending, which needs two weeks of records', if (f.income == null) 'income, as no regular pay is due in this time'].join('; ')}.',
            style: K.small,
          ),
        if (f.cardDebt > 0)
          Text(
            'Not counted: ${s.amount(f.cardDebt)} owed on cards without a '
            'planned payment.',
            style: K.small,
          ),
      ],
    );
  }
}

class _DueCard extends StatefulWidget {
  const _DueCard(this.stats, this.due);
  final _Stats stats;
  final List<DuePayment> due;

  @override
  State<_DueCard> createState() => _DueCardState();
}

class _DueCardState extends State<_DueCard> {
  int? _at;

  @override
  Widget build(BuildContext context) {
    final s = widget.stats, due = widget.due;
    final days = [
      for (var i = 0; i <= _ahead; i++)
        DateTime(s.today.year, s.today.month, s.today.day + i),
    ];
    // Overdue payments wait for today.
    int slot(DuePayment p) {
      final at = days.indexOf(localDay(p.date));
      return at < 0 ? 0 : at;
    }

    final sums = List.filled(days.length, 0);
    for (final p in due) {
      sums[slot(p)] += p.amount;
    }
    final shown = _at == null ? due : due.where((p) => slot(p) == _at).toList();
    final overdue = due.where((p) => localDay(p.date).isBefore(s.today)).length;
    return _StatCard(
      'Planned payments',
      'When and how much do I have to pay?',
      [
        if (due.isEmpty)
          Text(
            'Nothing is due in the next $_ahead days. Add bills, EMIs and '
            'deposits in Plan to see them here.',
            style: K.body,
          )
        else ...[
          _Headline(
            _at == null ? 'Next $_ahead days' : dayMonth(days[_at!]),
            s.amount(shown.fold(0, (sum, p) => sum + p.amount)),
            note: overdue == 0 || _at != null
                ? null
                : '$overdue overdue, shown under today',
          ),
          if (s.shown) ...[
            StatChart(
              slots: [
                for (final d in days)
                  (short: dayMonth(d), tiny: null, full: dayMonth(d)),
              ],
              bars: true,
              height: 112,
              series: [StatSeries('Due', ChartColors.moneyOut, sums)],
              selected: _at,
              onSelected: (i) => setState(() => _at = i),
            ),
            const SizedBox(height: K.s2),
          ],
          if (shown.isEmpty)
            Text('Nothing due on this day.', style: K.body)
          else
            _Rows(key: ValueKey(_at), [
              for (final p in shown)
                _Line(
                  p.item.title,
                  s.amount(p.amount),
                  note: localDay(p.date).isBefore(s.today)
                      ? 'Overdue since ${dayMonth(p.date)}'
                      : dayMonth(p.date),
                ),
            ], 'payments'),
        ],
      ],
    );
  }
}

class _DueCategoriesCard extends StatelessWidget {
  const _DueCategoriesCard(this.stats, this.due);
  final _Stats stats;
  final List<DuePayment> due;

  @override
  Widget build(BuildContext context) {
    final sums = <String, int>{};
    for (final p in due) {
      final name = planCategory(p.item, stats.byId);
      sums[name] = (sums[name] ?? 0) + p.amount;
    }
    final groups = sums.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    return _StatCard(
      'Planned payments by category',
      'What are my biggest payments ahead?',
      [
        _Rows([
          for (final g in groups)
            _Row(
              child: _AmountBar(
                label: g.key,
                amount: stats.amount(g.value),
                part: stats.part(g.value, groups.first.value),
                color: ChartColors.moneyOut,
              ),
            ),
        ], 'categories'),
      ],
    );
  }
}
