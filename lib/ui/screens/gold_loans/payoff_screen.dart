part of 'gold_loans_screen.dart';

/// One question, what can you pay each month, and one answer, when it ends.
class _PayoffScreen extends ConsumerStatefulWidget implements TintedPage {
  const _PayoffScreen(this.id);
  final String id;
  @override
  Color pageTint(BuildContext context) => AppFeature.goldLoans.color;

  @override
  ConsumerState<_PayoffScreen> createState() => _PayoffState();
}

class _PayoffState extends ConsumerState<_PayoffScreen> {
  String amount = '';

  /// Set only by plans saved when weekly and dated payments could be entered.
  bool weekly = false;
  final dated = <DateTime, int>{};
  DateTime anchor = _today;

  /// Changes when a choice fills the amount, so the field shows it.
  int filled = 0;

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

  void _fill(int paise) => setState(() {
    amount = rupeeInput(paise);
    filled++;
  });

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller, today = _today;
    final loan = app.goldLoans.where((l) => l.id == widget.id).firstOrNull;
    if (loan == null) {
      return const SubPage(title: 'Pledge unavailable', children: []);
    }
    final pay = parseRupees(amount, allowZero: true) ?? 0;
    final balance = loan.balance(today), rate = loan.terms.last.rateBps;
    final owed = balance.principal + balance.interest;
    Payoff? forecast(int each) => forecastGoldLoan(
      balance,
      rate,
      today,
      each,
      weekly: weekly,
      anchor: anchor,
      dated: dated,
    );
    // An estimate, so without paise.
    String about(int paise) => _value(app, (paise / 100).round() * 100);

    final planned = pay > 0 || dated.isNotEmpty;
    final end = planned ? forecast(pay) : null;
    final every = weekly ? 'week' : 'month';
    final interest = (balance.principal * rate / (weekly ? 520000 : 120000))
        .round();
    final upcoming = dated.entries.where((e) => e.key.isAfter(today)).toList()
      ..sort((a, b) => a.key.compareTo(b.key));

    final choices = <({String label, int each, int interest})>[];
    for (final (label, months) in const [
      ('In 6 months', 6),
      ('In 1 year', 12),
      ('In 2 years', 24),
    ]) {
      final needed = targetInstalment(
        balance,
        rate,
        today,
        nextMonth(today, months, today.day),
        weekly: weekly,
        anchor: anchor,
        dated: dated,
      );
      if (needed == null || needed == 0) continue;
      final each = (needed / 10000).ceil() * 10000;
      final result = forecast(each);
      if (result == null || choices.any((c) => c.each == each)) continue;
      choices.add((label: label, each: each, interest: result.interest));
    }

    void save() {
      if (app.saveGoldSchedule([
        loan.id,
      ], PayoffSchedule(anchor, pay, weekly, dated))) {
        _message(context, 'Plan saved');
      }
    }

    return SubPage(
      title: 'Clear this loan',
      subtitle: loan.title,
      hero: end != null
          ? HeaderFigure(
              label: 'You finish in',
              figure: Text(monthYear(end.day), style: K.heroAmount),
              note:
                  'You owe ${about(owed)} now and pay about ${about(end.interest)} interest.',
            )
          : HeaderFigure(
              label: 'You owe',
              figure: Text(about(owed), style: K.heroAmount),
              note: planned
                  ? 'This is too little to ever finish. Interest alone is about ${about(interest)} a $every.'
                  : 'Interest adds about ${about(interest)} every $every.',
            ),
      bottom: FilledButton(
        onPressed: planned ? save : null,
        child: const Text('Save plan'),
      ),
      children: [
        SectionTitle('What can you pay each $every?'),
        KeyedSubtree(
          key: ValueKey((filled, weekly)),
          child: _field(
            'Amount each $every',
            (s) => setState(() => amount = s),
            initial: amount,
            amount: true,
          ),
        ),
        if (weekly)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton(
              onPressed: () {
                weekly = false;
                anchor = today;
                pay > 0
                    ? _fill((pay * 52 / 12 / 10000).ceil() * 10000)
                    : setState(() {});
              },
              child: const Text('Pay monthly instead'),
            ),
          ),
        if (upcoming.isNotEmpty) ...[
          const SectionTitle('Payments you planned'),
          for (final e in upcoming)
            Padding(
              padding: const EdgeInsetsDirectional.only(start: K.rowPad),
              child: Row(
                children: [
                  Expanded(child: Text(fullDate(e.key), style: K.title)),
                  MoneyLabel(_value(app, e.value), style: K.title),
                  IconButton(
                    tooltip: 'Remove the payment on ${fullDate(e.key)}',
                    icon: const Icon(Icons.close_rounded, size: 20),
                    onPressed: () => setState(() => dated.remove(e.key)),
                  ),
                ],
              ),
            ),
        ],
        if (choices.isNotEmpty) ...[
          const SizedBox(height: K.s3),
          const SectionTitle('Or choose when to finish'),
          for (final c in choices)
            MenuRow(
              icon: c.each == pay ? Icons.check_rounded : Icons.flag_outlined,
              title: c.label,
              subtitle: 'About ${about(c.interest)} interest',
              value: MoneyLabel(
                '${_value(app, c.each)} a $every',
                style: K.amount,
              ),
              onTap: () => _fill(c.each),
            ),
        ],
        const SizedBox(height: K.s3),
        MenuRow(
          icon: AppFeature.debtPlan.icon,
          color: AppFeature.debtPlan.color,
          title: AppFeature.debtPlan.title,
          subtitle: 'See this with everything else you owe',
          onTap: () => _open(context, const DebtPlanScreen()),
        ),
        const SizedBox(height: K.s2),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: Text(
            'These are estimates at today’s rate, without renewal fees. Renew by ${fullDate(loan.terms.last.renewal)}.',
            style: K.small,
          ),
        ),
      ],
    );
  }
}
