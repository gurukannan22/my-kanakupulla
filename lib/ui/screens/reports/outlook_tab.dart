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
        Padding(
          padding: const EdgeInsets.fromLTRB(K.pad, K.s5, K.pad, 0),
          child: MenuRow(
            icon: AppFeature.trackers.icon,
            color: AppFeature.trackers.color,
            title: 'Subscriptions and refills',
            subtitle: tracked.count == 0
                ? 'See what renews, runs out or charges you.'
                : '${tracked.count} tracked, each month',
            value: tracked.count == 0
                ? null
                : MoneyLabel(
                    s.amount(_wholeRupees(tracked.monthly)),
                    style: K.amount,
                  ),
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Hero(
          'Expected in bank and cash on ${dayMonth(day.day)}',
          s.amount(_wholeRupees(day.balance)),
          note: !s.shown
              ? null
              : 'Lowest point: ${money(_wholeRupees(lowest.balance))} '
                    'on ${dayMonth(lowest.day)}',
        ),
        _StatCard(
          'Balance forecast',
          'Will I have enough money for my payments?',
          [
            if (s.shown && f.days.any((d) => d.balance != 0)) ...[
              StatChart(
                slots: [
                  for (final d in f.days)
                    (short: dayMonth(d.day), tiny: null, full: dayMonth(d.day)),
                ],
                series: [
                  StatSeries('Expected balance', ChartColors.first, [
                    for (final d in f.days) d.balance,
                  ], dashed: true),
                ],
                selected: _at,
                onSelected: (i) => setState(() => _at = i),
              ),
              const SizedBox(height: K.s3),
              if (lowest.balance < 0) ...[
                Notice(
                  'You may be short by ${money(_wholeRupees(-lowest.balance))} '
                  'on ${dayMonth(lowest.day)}.',
                  tone: K.noticeWarn,
                  icon: Icons.warning_amber_rounded,
                ),
                const SizedBox(height: K.s2),
              ],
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
            _Line(
              'Left on ${dayMonth(f.days.last.day)}',
              s.amount(_wholeRupees(f.end)),
              strong: true,
            ),
            const SizedBox(height: K.s2),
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
          if (s.shown) ...[
            _DueCalendar(
              days: days,
              sums: sums,
              overdue: overdue > 0,
              selected: _at,
              onSelected: (i) => setState(() => _at = i == _at ? null : i),
            ),
            const SizedBox(height: K.s2),
          ],
          _Line(
            _at == null ? 'Next $_ahead days' : dayMonth(days[_at!]),
            s.amount(shown.fold(0, (sum, p) => sum + p.amount)),
            note: overdue == 0 || _at != null
                ? null
                : '$overdue overdue, shown under today',
            strong: true,
          ),
          if (shown.isEmpty)
            Text('Nothing due on this day.', style: K.body)
          else
            _Rows(key: ValueKey(_at), [
              for (final p in shown)
                _Row(
                  leading: PlanIcon(p.item),
                  child: AdaptivePair(
                    primary: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(p.item.title, style: K.title),
                        if (localDay(p.date).isBefore(s.today))
                          Text(
                            'Overdue since ${dayMonth(p.date)}',
                            style: K.small.copyWith(color: K.destructive),
                          )
                        else
                          Text(dayMonth(p.date), style: K.small),
                      ],
                    ),
                    secondary: MoneyLabel(s.amount(p.amount), style: K.amount),
                  ),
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
              leading: _GroupCircle(g.key),
              child: _AmountBar(
                label: g.key,
                amount: stats.amount(g.value),
                part: stats.part(g.value, groups.first.value),
                color: _groupColor(context, g.key),
              ),
            ),
        ], 'categories'),
      ],
    );
  }
}

/// The days ahead by week, with a dot on each day something is due.
class _DueCalendar extends StatelessWidget {
  const _DueCalendar({
    required this.days,
    required this.sums,
    required this.overdue,
    required this.selected,
    required this.onSelected,
  });
  final List<DateTime> days;
  final List<int> sums;

  /// Whether today also holds payments that are late.
  final bool overdue;
  final int? selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) {
    final before = days.first.weekday - 1;
    final weeks = ((before + days.length) / 7).ceil();
    Widget cell(int place) {
      final i = place - before;
      if (i >= days.length) return const SizedBox.shrink();
      final day = DateTime(
        days.first.year,
        days.first.month,
        days.first.day + i,
      );
      if (i < 0) {
        return ExcludeSemantics(
          child: Center(
            child: Text(
              '${day.day}',
              textScaler: TextScaler.noScaling,
              style: K.label.copyWith(color: K.faint),
            ),
          ),
        );
      }
      final on = i == selected;
      final due = sums[i] > 0;
      return Semantics(
        button: true,
        selected: on,
        label:
            '${dayMonth(day)}, ${due ? '${money(sums[i])} due' : 'nothing due'}',
        excludeSemantics: true,
        onTap: () => onSelected(i),
        child: PressInk(
          borderRadius: BorderRadius.circular(K.rXs),
          onTap: () => onSelected(i),
          child: AnimatedContainer(
            duration: snapDurationOf(context),
            decoration: BoxDecoration(
              color: on
                  ? context.tint
                  : i == 0
                  ? K.soft
                  : null,
              borderRadius: BorderRadius.circular(K.rXs),
            ),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  '${day.day}',
                  textScaler: TextScaler.noScaling,
                  style: K.title.copyWith(color: on ? K.onTint : K.text),
                ),
                const SizedBox(height: 3),
                Container(
                  width: 6,
                  height: 6,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: !due
                        ? null
                        : on
                        ? K.onTint
                        : i == 0 && overdue
                        ? K.destructive
                        : context.tintInk,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Column(
      children: [
        ExcludeSemantics(
          child: Row(
            children: [
              for (final name in _weekdays)
                Expanded(
                  child: Text(
                    name[0],
                    textAlign: TextAlign.center,
                    textScaler: TextScaler.noScaling,
                    style: K.small,
                  ),
                ),
            ],
          ),
        ),
        for (var week = 0; week < weeks; week++)
          SizedBox(
            height: 48,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var day = 0; day < 7; day++)
                  Expanded(child: cell(week * 7 + day)),
              ],
            ),
          ),
      ],
    );
  }
}
