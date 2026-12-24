part of 'gold_loans_screen.dart';

class _PayoffScreen extends ConsumerStatefulWidget implements TintedPage {
  const _PayoffScreen(this.ids);
  final List<String> ids;
  @override
  Color pageTint(BuildContext context) => AppFeature.goldLoans.color;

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
    final value = await showSnappyDialog<int>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Payment on ${fullDate(day)}'),
        content: _field('Amount', (s) => input = s, amount: true),
        actions: [
          DialogActions(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final value = parseRupees(input);
                  if (value != null) Navigator.pop(context, value);
                },
                child: const Text('Add payment'),
              ),
            ],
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
    var totalInterest = 0;
    ({GoldLoan loan, int saved})? best;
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
      } else {
        totalInterest += base.interest;
        if (last == null || base.day.isAfter(last)) last = base.day;
        if (faster != null) {
          final saved = base.interest - faster.interest;
          if (saved > (best?.saved ?? 0)) best = (loan: l, saved: saved);
        }
      }
      final hasEstimate = pay > 0 || dates.isNotEmpty;
      final coversInterest =
          pay * (isWeekly ? 52 : 12) * 10000 > balance.principal * rate;
      cards.add(
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: K.rowPad,
            vertical: K.s3,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ProductBadge.pledge(l.lender, size: 32),
                  const SizedBox(width: 10),
                  Expanded(
                    child: AdaptivePair(
                      primary: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(l.title, style: K.title),
                          const SizedBox(height: 2),
                          Text(
                            'Next renewal · ${fullDate(l.terms.last.renewal)}',
                            style: K.small,
                          ),
                        ],
                      ),
                      secondary: MoneyLabel(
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
                const SizedBox(height: K.s2),
              if (hasEstimate)
                Text(
                  base != null
                      ? 'Estimated payoff · ${fullDate(base.day)} · Interest ${_value(app, base.interest)}'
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
                  'Recent pace · ${_value(app, recent)}/month · ${observed == null ? 'No payoff within 50 years' : fullDate(observed.day)}',
                  style: K.small,
                ),
              ],
              if (bonus > 0 && faster != null) ...[
                const SizedBox(height: 6),
                Text(
                  'Extra payment here · ${fullDate(faster.day)}${base == null ? '' : ' · ${base.day.difference(faster.day).inDays} days earlier · ${_value(app, math.max(0, base.interest - faster.interest))} interest saved'}',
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

    void savePlan() {
      if (app.saveGoldSchedule(
        selected,
        PayoffSchedule(anchor, entered, weekly, dated),
      )) {
        _message(context, 'Repayment plan saved');
      }
    }

    return SubPage(
      title: 'Payoff planner',
      bottom: FilledButton(
        onPressed: selected.isNotEmpty && (entered > 0 || dated.isNotEmpty)
            ? savePlan
            : null,
        child: const Text('Save plan'),
      ),
      children: [
        const SectionTitle('Selected pledges'),
        Wrap(
          spacing: K.s2,
          runSpacing: K.s1,
          children: [
            for (final l in loans)
              FilterChip(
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
        const SizedBox(height: K.s3),
        const SectionTitle('Repayment plan'),
        _field(
          'Regular payment per selected pledge',
          (s) => setState(() {
            edited = true;
            amount = s;
          }),
          initial: amount,
          amount: true,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: PillChoices(
            options: const ['Pay weekly', 'Pay monthly'],
            selected: weekly ? 'Pay weekly' : 'Pay monthly',
            onSelected: (v) => setState(() {
              edited = true;
              weekly = v == 'Pay weekly';
              anchor = today;
            }),
          ),
        ),
        for (final e in upcomingDated)
          Padding(
            padding: const EdgeInsetsDirectional.only(start: K.rowPad),
            child: Row(
              children: [
                Icon(Icons.event_outlined, size: 22, color: K.text),
                const SizedBox(width: K.s3),
                Expanded(child: Text(fullDate(e.key), style: K.title)),
                MoneyLabel(_value(app, e.value), style: K.title),
                IconButton(
                  tooltip: 'Remove dated payment',
                  icon: const Icon(Icons.close_rounded, size: 20),
                  onPressed: () => setState(() {
                    edited = true;
                    dated.remove(e.key);
                  }),
                ),
              ],
            ),
          ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            onPressed: addDated,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Add a dated payment'),
          ),
        ),
        const SizedBox(height: K.s2),
        const SectionTitle('Compare scenarios'),
        _pair(
          _field(
            'Extra payment',
            (s) => setState(() => extra = s),
            amount: true,
          ),
          CalendarDateField(
            label: 'Finish by',
            value: target,
            onSelected: (d) =>
                setState(() => target = d.isBefore(today) ? today : d),
            onClear: () => setState(() => target = null),
            clearTooltip: 'Clear target date',
          ),
        ),
        const SizedBox(height: K.s2),
        const SectionTitle('Forecast'),
        if (all && last != null) ...[
          Notice(
            'All selected pledges cleared by ${fullDate(last)} · Interest ${_value(app, totalInterest)}',
            tone: K.badgeGreen,
            icon: Icons.event_available_rounded,
          ),
          const SizedBox(height: K.s2),
        ],
        if (best case final b? when selected.length > 1) ...[
          Notice(
            'The extra payment saves the most interest on ${b.loan.title}: ${_value(app, b.saved)}. Its next renewal is ${fullDate(b.loan.terms.last.renewal)}.',
            icon: Icons.lightbulb_outline_rounded,
          ),
          const SizedBox(height: K.s2),
        ],
        ...divided(cards),
        const SizedBox(height: K.s3),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: Text(
            'Estimates assume the current rate continues, simple daily interest, and weekly or monthly payments from the plan’s start date. Recent pace uses recorded payments over up to 90 days. Renewal fees are excluded.',
            style: K.small,
          ),
        ),
      ],
    );
  }
}
