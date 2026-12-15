part of 'gold_loans_screen.dart';

class _PayoffScreen extends ConsumerStatefulWidget {
  const _PayoffScreen(this.ids);
  final List<String> ids;
  @override
  ConsumerState<_PayoffScreen> createState() => _PayoffState();
}

class _PayoffState extends ConsumerState<_PayoffScreen> {
  late final selected = widget.ids.toSet();
  String amount = '', extra = '';
  bool weekly = false;
  DateTime? target;
  DateTime anchor = _today;
  final dated = <DateTime, int>{};
  bool edited = false;

  @override
  void initState() {
    super.initState();
    if (widget.ids.length == 1) {
      final plan = ref
          .read(bookControllerProvider)
          .goldLoans
          .where((l) => l.id == widget.ids.first)
          .firstOrNull
          ?.schedule;
      if (plan != null) {
        weekly = plan.weekly;
        amount = (plan.amount / 100).toString();
        anchor = plan.anchor;
        dated.addAll(plan.dated);
      }
    }
  }

  Future<void> addDated() async {
    final next = _today.add(const Duration(days: 1));
    final day = await showDatePicker(
      context: context,
      initialDate: next,
      firstDate: next,
      lastDate: DateTime(2200),
    );
    if (day == null || !mounted) return;
    var input = '';
    final value = await showDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Payment on ${calendarDate(day)}'),
        content: _field('Amount (₹)', (s) => input = s, numeric: true),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () {
              final value = parseRupees(input);
              if (value != null) Navigator.pop(context, value);
            },
            child: const Text('Add payment'),
          ),
        ],
      ),
    );
    if (value != null && mounted) {
      setState(() {
        edited = true;
        dated[day] = value;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller, today = _today;
    final loans = app.goldLoans.where((l) => widget.ids.contains(l.id));
    final entered = parseRupees(amount, allowZero: true) ?? 0,
        bonus = parseRupees(extra) ?? 0;
    final cards = <Widget>[];
    DateTime? last;
    bool all = true;
    for (final l in loans.where((l) => selected.contains(l.id))) {
      final balance = l.balance(today), rate = l.terms.last.rateBps;
      final saved = edited ? null : l.schedule;
      final pay = saved?.amount ?? entered,
          isWeekly = saved?.weekly ?? weekly,
          dates = saved?.dated ?? dated;
      final origin = saved?.anchor ?? anchor;
      final base = forecastGoldLoan(
        balance,
        rate,
        today,
        pay,
        weekly: isWeekly,
        anchor: origin,
        dated: dates,
      );
      final recent = l.recentMonthly(today);
      final observed = recent > 0
          ? forecastGoldLoan(balance, rate, today, recent)
          : null;
      final faster = bonus > 0
          ? forecastGoldLoan(
              balance,
              rate,
              today,
              pay,
              weekly: isWeekly,
              anchor: origin,
              dated: dates,
              extra: bonus,
            )
          : null;
      final needed = target == null
          ? null
          : targetInstalment(
              balance,
              rate,
              today,
              target!,
              weekly: isWeekly,
              anchor: origin,
              dated: dates,
            );
      if (base == null) {
        all = false;
      } else if (last == null || base.day.isAfter(last)) {
        last = base.day;
      }
      final hasEstimate = pay > 0 || dates.isNotEmpty;
      final coversInterest =
          pay * (isWeekly ? 52 : 12) * 10000 > balance.principal * rate;
      cards.add(
        KCard(
          borderColor: K.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProductBadge.pledge(l.lender, size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _ResponsivePair(
                      primary: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.title, style: K.title),
                          const SizedBox(height: 2),
                          Text(
                            'Next renewal · ${calendarDate(l.terms.last.renewal)}',
                            style: K.small,
                          ),
                        ],
                      ),
                      secondaryBuilder: (_) => MoneyLabel(
                        _value(app, balance.principal + balance.interest),
                        style: K.amount,
                      ),
                    ),
                  ),
                ],
              ),
              if (hasEstimate ||
                  recent > 0 ||
                  (bonus > 0 && faster != null) ||
                  target != null)
                const Divider(height: 20),
              if (hasEstimate)
                Text(
                  base != null
                      ? 'Estimated payoff · ${calendarDate(base.day)} · Interest ${_value(app, base.interest)}'
                      : !coversInterest
                      ? 'Payment does not cover ongoing interest.'
                      : 'No payoff within 50 years.',
                  style: K.bodyStrong.copyWith(
                    color: base != null ? K.positive : K.destructive,
                  ),
                ),
              if (recent > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'Recent pace · ${_value(app, recent)}/month · ${observed == null ? 'No payoff within 50 years' : calendarDate(observed.day)}',
                  style: K.small,
                ),
              ],
              if (bonus > 0 && faster != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Extra payment here · ${calendarDate(faster.day)}${base == null ? '' : ' · ${base.day.difference(faster.day).inDays} days earlier · ${_value(app, math.max(0, base.interest - faster.interest))} interest saved'}',
                  style: K.body.copyWith(color: K.positive),
                ),
              ],
              if (target != null) ...[
                const SizedBox(height: 6),
                Text(
                  needed == null
                      ? 'Target is before the next instalment.'
                      : 'To finish by target · ${_value(app, needed)} ${isWeekly ? 'weekly' : 'monthly'}',
                  style: K.bodyStrong,
                ),
              ],
            ],
          ),
        ),
      );
    }

    final upcomingDated = dated.entries
        .where((e) => e.key.isAfter(today))
        .toList();

    return SubPage(
      title: 'Payoff planner',
      children: [
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 9),
          child: Eyebrow('SELECTED PLEDGES'),
        ),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            for (final l in loans)
              FilterChip(
                avatar: ProductBadge.pledge(l.lender, size: 20),
                label: Text(l.title),
                selected: selected.contains(l.id),
                onSelected: (v) => setState(() {
                  if (v) {
                    selected.add(l.id);
                  } else {
                    selected.remove(l.id);
                  }
                }),
              ),
          ],
        ),
        const SizedBox(height: 20),
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 9),
          child: Eyebrow('REPAYMENT PLAN'),
        ),
        KCard(
          borderColor: K.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(
                'Regular payment per selected pledge (₹)',
                (s) => setState(() {
                  edited = true;
                  amount = s;
                }),
                initial: amount,
                numeric: true,
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: Text(weekly ? 'Pay weekly' : 'Pay monthly'),
                value: weekly,
                onChanged: (v) => setState(() {
                  edited = true;
                  weekly = v;
                  anchor = today;
                }),
              ),
              if (upcomingDated.isNotEmpty) const Divider(height: 16),
              for (final e in upcomingDated)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${calendarDate(e.key)} · ${_value(app, e.value)}',
                          style: K.bodyStrong,
                        ),
                      ),
                      IconButton(
                        tooltip: 'Remove dated payment',
                        icon: const Icon(Icons.close, size: 18),
                        onPressed: () => setState(() {
                          edited = true;
                          dated.remove(e.key);
                        }),
                      ),
                    ],
                  ),
                ),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: addDated,
                  icon: const Icon(Icons.add),
                  label: const Text('Add a dated payment'),
                ),
              ),
              if (selected.isNotEmpty && (entered > 0 || dated.isNotEmpty)) ...[
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: () {
                    if (app.saveGoldSchedule(
                      selected,
                      PayoffSchedule(anchor, entered, weekly, dated),
                    )) {
                      _message(context, 'Repayment plan saved');
                    }
                  },
                  child: const Text('Save plan for selected pledges'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 9),
          child: Eyebrow('COMPARE SCENARIOS'),
        ),
        KCard(
          borderColor: K.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(
                'Compare one extra payment today (₹)',
                (s) => setState(() => extra = s),
                numeric: true,
              ),
              _dateField(
                context,
                'Target closure date',
                target ?? today,
                (d) => setState(() => target = d),
                first: today,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 9),
          child: Eyebrow('FORECAST'),
        ),
        if (all && last != null) ...[
          Notice(
            'All selected pledges cleared by ${calendarDate(last)}',
            tone: K.badgeGreen,
            icon: Icons.event_available_rounded,
          ),
          const SizedBox(height: 12),
        ],
        for (var i = 0; i < cards.length; i++) ...[
          if (i > 0) const SizedBox(height: 12),
          cards[i],
        ],
        const SizedBox(height: 16),
        const Notice(
          'Estimates assume the current rate continues, simple daily interest, and weekly or monthly payments from the plan’s start date. Recent pace uses recorded payments over up to 90 days. Renewal fees are excluded.',
        ),
      ],
    );
  }
}
