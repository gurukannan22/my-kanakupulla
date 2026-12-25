part of 'reports_screen.dart';

AddAction _addInvestmentAction(BuildContext context, _Stats stats) => AddAction(
  label: 'Add investment',
  tooltip: 'Add investment',
  onPressed: () => openAddAccount(
    context,
    investmentsOnly: true,
    initiallyTogether: stats.workspace == 'together',
  ),
);

void _updateInvestment(
  BuildContext context,
  _Stats stats,
  LedgerAccount account,
) => pushPage(
  context,
  _InvestmentValueForm(account: account, workspace: stats.workspace),
);

class _InvestmentsTab extends StatelessWidget {
  const _InvestmentsTab(this.stats);
  final _Stats stats;

  @override
  Widget build(BuildContext context) {
    final s = stats;
    final each = s.investments.each;
    final loose = !s.canEditInvestments
        ? <PlannerItem>[]
        : plansWithoutAccount(s.app, PlanType.investment, s.workspace);
    if (each.isEmpty && loose.isEmpty) {
      return Padding(
        padding: const EdgeInsets.all(K.pad),
        child: const EmptyState(
          icon: Icons.trending_up_rounded,
          title: 'No investments yet',
          message: 'Add a deposit, fund, shares or gold to track its value.',
        ),
      );
    }
    final open = [
      for (final w in each)
        if (!w.account.archived && !s.app.isMatured(w.account)) w,
    ];
    final matured = each.where((w) => s.app.isMatured(w.account)).toList();
    final archived = each
        .where((w) => w.account.archived && !s.app.isMatured(w.account))
        .toList();
    final waiting = [for (final w in open) ...w.waitingValues];
    final stale = [
      for (final w in open)
        if (!waiting.any((item) => item.account == w.account.id) &&
            w.staleOn(s.today))
          w,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (each.isNotEmpty) _WorthCard(s, key: ValueKey(s.chartKey)),
        if (waiting.isNotEmpty) _WaitingCard(s, waiting),
        const SectionTitle('Holdings'),
        for (final w in open) _HoldingRow(s, w, editable: true),
        if (matured.isNotEmpty) _ClosedHoldings(s, 'Matured', matured),
        if (archived.isNotEmpty) _ClosedHoldings(s, 'Archived', archived),
        if (each.isNotEmpty) ...[_GrowthCard(s), _MixCard(s)],
        if (stale.isNotEmpty) _StaleCard(s, stale),
        if (loose.isNotEmpty)
          _StatCard(
            'Valuations without an account',
            'Open one to choose its investment.',
            const [],
            strips: [
              for (final item in loose)
                PlanCard(item, readOnly: s.workspace != s.app.workspace),
            ],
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

/// Valuations that were saved, but that no balance shows yet.
class _WaitingCard extends StatelessWidget {
  const _WaitingCard(this.stats, this.waiting);
  final _Stats stats;
  final List<PlannerItem> waiting;

  @override
  Widget build(BuildContext context) => _StatCard(
    'Values waiting to apply',
    'These values are saved. Apply one to include it in the balance.',
    [
      for (final item in waiting) ...[
        _Line(
          stats.byId[item.account]!.name,
          stats.amount(item.amount),
          note: 'Valued ${fullDate(item.date!)}',
        ),
        RowActions(
          strong: true,
          children: [
            TextButton(
              onPressed: () {
                final done = stats.app.applyValuation(item);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      done
                          ? 'Investment value updated'
                          : 'Could not update this value',
                    ),
                  ),
                );
              },
              child: const Text('Use this value'),
            ),
          ],
        ),
      ],
    ],
  );
}

class _HoldingRow extends StatelessWidget {
  const _HoldingRow(this.stats, this.worth, {this.editable = false});
  final _Stats stats;
  final InvestmentWorth worth;
  final bool editable;

  @override
  Widget build(BuildContext context) {
    final account = worth.account;
    final payout = stats.workspace == 'me' && !editable
        ? stats.app.depositPayout(account)
        : null;
    return Column(
      children: [
        MenuRow(
          icon: accountIcon(account.icon),
          title: account.name,
          subtitle: payout == null
              ? 'Put in ${stats.amount(worth.invested)} · Gain ${stats.signed(worth.growth)}'
              : 'Paid out ${stats.amount(payout.amountPaise)} · ${fullDate(payout.date)}',
          value: MoneyLabel(stats.amount(worth.value)),
          onTap: () => _openAccount(context, stats, account),
        ),
        if (editable)
          RowActions(
            children: [
              TextButton(
                onPressed: () => _updateInvestment(context, stats, account),
                child: const Text('Update value'),
              ),
            ],
          ),
      ],
    );
  }
}

class _ClosedHoldings extends StatelessWidget {
  const _ClosedHoldings(this.stats, this.title, this.holdings);
  final _Stats stats;
  final String title;
  final List<InvestmentWorth> holdings;

  @override
  Widget build(BuildContext context) => ExpansionTile(
    title: Text(title),
    children: [for (final w in holdings) _HoldingRow(stats, w)],
  );
}

class _InvestmentValueForm extends ConsumerStatefulWidget
    implements TintedPage {
  const _InvestmentValueForm({required this.account, required this.workspace});
  final LedgerAccount account;
  final String workspace;

  @override
  Color pageTint(BuildContext context) => AppFeature.investments.color;

  @override
  ConsumerState<_InvestmentValueForm> createState() =>
      _InvestmentValueFormState();
}

class _InvestmentValueFormState extends ConsumerState<_InvestmentValueForm> {
  final _form = GlobalKey<FormState>();
  final _amount = TextEditingController();
  final _id = newFormId('valuation-');
  DateTime _date = DateTime.now();
  bool _edited = false;
  String _error = '';

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  void _save({required bool apply}) {
    if (!validateVisibleFields(_form)) return;
    final app = ref.read(bookControllerProvider);
    final item = PlannerItem(
      id: _id,
      workspace: widget.workspace,
      type: PlanType.investment,
      account: widget.account.id,
      title: widget.account.name,
      date: _date,
      amount: parseRupees(_amount.text, allowZero: true)!,
    );
    if (app.saveInvestmentValuation(item, updateBalance: apply)) {
      Navigator.pop(context);
    } else {
      setState(
        () => _error = 'Choose today or an earlier date and an open holding.',
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final date = DateUtils.dateOnly(_date);
    final amount = parseRupees(_amount.text, allowZero: true);
    final old = accountBalanceOn(
      widget.account,
      app.ledger.transactionsFor(widget.workspace),
      date,
    );
    return FormPage(
      formKey: _form,
      title: 'Update value',
      subtitle: widget.account.name,
      saveLabel: 'Save and update balance',
      onSave: () => _save(apply: true),
      hasEdits: _edited,
      onChanged: () => setState(() => _edited = true),
      error: _error,
      children: [
        AmountField(
          controller: _amount,
          labelText: 'Value',
          validator: (text) => parseRupees(text ?? '', allowZero: true) == null
              ? 'Enter a valid value'
              : null,
        ),
        const SizedBox(height: K.s3),
        CalendarDateField(
          label: 'Value on',
          value: date,
          lastDate: DateTime.now(),
          onSelected: (value) => setState(() {
            _date = value;
            _edited = true;
          }),
        ),
        const SizedBox(height: K.s3),
        if (amount != null)
          Text(
            app.showBalance
                ? 'On ${dayMonth(date)}: ${planAmount(old)} → ${planAmount(amount)}'
                : 'On ${dayMonth(date)}: ${K.masked}',
          ),
        const Text('Later deposits and applied values stay in place.'),
        const SizedBox(height: K.s3),
        TextButton(
          onPressed: () => _save(apply: false),
          child: const Text('Save only'),
        ),
      ],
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
          onTap: () => _updateInvestment(context, stats, w.account),
        ),
    ],
  );
}
