part of 'gold_loans_screen.dart';

class _PayoffScreen extends ConsumerStatefulWidget implements TintedPage {
  const _PayoffScreen(this.id);
  final String id;
  @override
  Color pageTint(BuildContext context) => AppFeature.goldLoans.color;

  @override
  ConsumerState<_PayoffScreen> createState() => _PayoffState();
}

class _PayoffState extends ConsumerState<_PayoffScreen> {
  String amount = '', extra = '';
  bool weekly = false;
  DateTime? target;
  DateTime anchor = _today;
  final dated = <DateTime, int>{};

  @override
  void initState() {
    super.initState();
    final plan = ref
        .read(bookControllerProvider)
        .goldLoans
        .where((l) => l.id == widget.id)
        .firstOrNull
        ?.schedule;
    if (plan == null) return;
    weekly = plan.weekly;
    if (plan.amount > 0) amount = rupeeInput(plan.amount);
    anchor = plan.anchor;
    dated.addAll(plan.dated);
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
        dated[day] = value;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller, today = _today;
    final loan = app.goldLoans.where((l) => l.id == widget.id).firstOrNull;
    if (loan == null) {
      return const SubPage(title: 'Pledge unavailable', children: []);
    }
    final pay = parseRupees(amount, allowZero: true) ?? 0,
        bonus = parseRupees(extra) ?? 0;
    final balance = loan.balance(today), rate = loan.terms.last.rateBps;
    Payoff? forecast({int extra = 0}) => forecastGoldLoan(
      balance,
      rate,
      today,
      pay,
      weekly: weekly,
      anchor: anchor,
      dated: dated,
      extra: extra,
    );
    final planned = pay > 0 || dated.isNotEmpty;
    final base = planned ? forecast() : null;
    final faster = bonus > 0 ? forecast(extra: bonus) : null;
    final recent = loan.recentMonthly(today);
    final observed = recent > 0
        ? forecastGoldLoan(balance, rate, today, recent)
        : null;
    final needed = target == null
        ? null
        : targetInstalment(
            balance,
            rate,
            today,
            target!,
            weekly: weekly,
            anchor: anchor,
            dated: dated,
          );
    final coversInterest =
        pay * (weekly ? 52 : 12) * 10000 > balance.principal * rate;
    final monthlyInterest = (balance.principal * rate / 120000).round();
    final renewal = loan.terms.last.renewal;
    final upcomingDated =
        dated.entries.where((e) => e.key.isAfter(today)).toList()
          ..sort((a, b) => a.key.compareTo(b.key));

    void savePlan() {
      if (app.saveGoldSchedule([
        loan.id,
      ], PayoffSchedule(anchor, pay, weekly, dated))) {
        _message(context, 'Repayment plan saved');
      }
    }

    return SubPage(
      title: 'Payoff plan',
      subtitle: loan.title,
      hero: base != null
          ? HeaderFigure(
              label: 'Cleared by',
              figure: Text(fullDate(base.day), style: K.heroAmount),
              note:
                  'Owed ${_value(app, balance.principal + balance.interest)} · Interest to pay ${_value(app, base.interest)}',
            )
          : HeaderFigure(
              label: 'Owed today',
              figure: Text(
                _value(app, balance.principal + balance.interest),
                style: K.heroAmount,
              ),
              note: !planned
                  ? 'Enter a payment to see when it ends.'
                  : coversInterest
                  ? 'Not cleared within 50 years at this pace.'
                  : 'This payment does not cover the interest.',
            ),
      bottom: FilledButton(
        onPressed: planned ? savePlan : null,
        child: const Text('Save plan'),
      ),
      children: [
        Notice(
          'This pledge adds about ${_value(app, monthlyInterest)} of interest a month. Pay more than that to bring the loan down.',
          icon: Icons.lightbulb_outline_rounded,
        ),
        const SizedBox(height: K.s2),
        const SectionTitle('Repayment plan'),
        _field(
          'Regular payment',
          (s) => setState(() => amount = s),
          initial: amount,
          amount: true,
        ),
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: PillChoices(
            options: const ['Pay weekly', 'Pay monthly'],
            selected: weekly ? 'Pay weekly' : 'Pay monthly',
            onSelected: (v) => setState(() {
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
                  onPressed: () => setState(() => dated.remove(e.key)),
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
        if (recent > 0)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
            child: Text(
              'You recently paid about ${_value(app, recent)} a month. ${observed == null ? 'That does not clear the loan within 50 years.' : 'That clears it by ${fullDate(observed.day)}.'}',
              style: K.small,
            ),
          ),
        const SizedBox(height: K.s3),
        const SectionTitle('Finish sooner'),
        _pair(
          _field(
            'Extra payment today',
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
        if (faster != null) ...[
          Notice(
            base == null
                ? 'With the extra payment it is cleared by ${fullDate(faster.day)}.'
                : 'The extra payment clears it ${base.day.difference(faster.day).inDays} days earlier and saves about ${_value(app, math.max(0, base.interest - faster.interest))} of interest.',
            tone: K.badgeGreen,
            icon: Icons.trending_down_rounded,
          ),
          const SizedBox(height: K.s2),
        ],
        if (target != null) ...[
          Notice(
            needed == null
                ? 'That date is before the next payment.'
                : 'To finish by ${fullDate(target!)}, pay ${_value(app, needed)} ${weekly ? 'a week' : 'a month'}.',
            icon: Icons.flag_outlined,
          ),
          const SizedBox(height: K.s2),
        ],
        const SizedBox(height: K.s2),
        MenuRow(
          icon: AppFeature.debtPlan.icon,
          color: AppFeature.debtPlan.color,
          title: AppFeature.debtPlan.title,
          subtitle: 'See this pledge together with everything you owe',
          onTap: () => _open(context, const DebtPlanScreen()),
        ),
        const SizedBox(height: K.s2),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: Text(
            'Estimates use simple daily interest at the current rate and leave out renewal fees. The next renewal is on ${fullDate(renewal)}.',
            style: K.small,
          ),
        ),
      ],
    );
  }
}
