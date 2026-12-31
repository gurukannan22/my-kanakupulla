part of 'reports_screen.dart';

/// Every investment and what it is worth, by kind. Charts are in Statistics.
class InvestmentsScreen extends ConsumerWidget implements TintedPage {
  const InvestmentsScreen({super.key, this.workspace});

  /// The book to show; the open one when null.
  final String? workspace;

  @override
  Color pageTint(BuildContext context) => AppFeature.investments.color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final s = _Stats(app, StatRange.month, null, workspace: workspace);
    final each = s.investments.each;
    final loose = !s.canEditInvestments
        ? <PlannerItem>[]
        : plansWithoutAccount(app, PlanType.investment, s.workspace);
    final open = [
      for (final w in each)
        if (!w.account.archived && !app.isMatured(w.account)) w,
    ];
    final matured = each.where((w) => app.isMatured(w.account)).toList();
    final archived = each
        .where((w) => w.account.archived && !app.isMatured(w.account))
        .toList();
    final waiting = [for (final w in open) ...w.waitingValues];
    final stale = [
      for (final w in open)
        if (!waiting.any((item) => item.account == w.account.id) &&
            w.staleOn(s.today))
          w,
    ];
    final growth = s.investments.each.fold(0, (sum, w) => sum + w.growth);
    final putIn = s.investments.each.fold(0, (sum, w) => sum + w.invested);
    return SubPage(
      title: 'Investments',
      hero: each.isEmpty
          ? null
          : HeaderFigure(
              label: 'Total worth today',
              figure: Text(
                s.amount(app.investmentTotalFor(s.workspace)),
                style: K.heroAmount,
              ),
              note: 'Put in ${s.amount(putIn)} · Gain ${s.signed(growth)}',
            ),
      add: s.canEditInvestments ? _addInvestmentAction(context, s) : null,
      children: [
        if (each.isEmpty && loose.isEmpty)
          const EmptyState(
            icon: Icons.trending_up_rounded,
            title: 'No investments yet',
            message: 'Add a deposit, fund, shares or gold to track its value.',
          ),
        if (s.workspace == 'me' && app.weighedGold.isNotEmpty)
          const _GoldToday(),
        if (waiting.isNotEmpty) _WaitingCard(s, waiting),
        for (final sort in InvestmentSort.values)
          if ([
                for (final w in open)
                  if (InvestmentSort.of(w.account) == sort) w,
              ]
              case final holdings when holdings.isNotEmpty)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SectionTitle(
                  sort.label,
                  note: s.amount(holdings.fold(0, (sum, w) => sum + w.value)),
                ),
                for (final w in holdings) _HoldingRow(s, w, editable: true),
                const SizedBox(height: K.s3),
              ],
            ),
        if (matured.isNotEmpty) _ClosedHoldings(s, 'Matured', matured),
        if (archived.isNotEmpty) _ClosedHoldings(s, 'Archived', archived),
        if (stale.isNotEmpty) _StaleCard(s, stale),
        if (loose.isNotEmpty)
          _StatCard(
            'Valuations without an account',
            'Open one to choose its investment.',
            const [],
            strips: [
              for (final item in loose)
                PlanCard(item, readOnly: s.workspace != app.workspace),
            ],
          ),
        if (each.isNotEmpty) ...[
          const SizedBox(height: K.s4),
          MenuRow(
            icon: Icons.insights_rounded,
            title: 'Growth and mix',
            subtitle: 'Charts in Statistics',
            onTap: () => pushPage(
              context,
              ReportsScreen(
                tab: StatTab.investments,
                investmentWorkspace: s.workspace,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Today's gold price, and one tap to value all weighed gold at it.
class _GoldToday extends ConsumerWidget {
  const _GoldToday();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(goldPricesProvider) == null) return const SizedBox.shrink();
    final app = ref.watch(bookStateProvider).controller;
    final price = ref.watch(goldPriceProvider).value;
    final due = price == null ? const [] : app.goldToRevalue(price);
    return Padding(
      padding: const EdgeInsets.only(bottom: K.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Gold price today'),
          GoldPriceLine(
            physical: app.weighedGold.any(
              (a) => a.goldInvestmentType != GoldInvestmentType.digital,
            ),
          ),
          if (due.isNotEmpty) ...[
            const SizedBox(height: K.s2),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
              child: RowActions(
                strong: true,
                children: [
                  TextButton(
                    onPressed: () {
                      final count = app.updateGoldValues(price!);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            count == 1
                                ? '1 gold value updated'
                                : '$count gold values updated',
                          ),
                        ),
                      );
                    },
                    child: const Text('Update my gold to this price'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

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
              ? [
                  if (stats.app.goldHolding(account) case final gold?
                      when stats.shown)
                    '${goldWeight(gold.weightMg)} ${gold.purity.label}',
                  'Put in ${stats.amount(worth.invested)}',
                  'Gain ${stats.signed(worth.growth)}',
                ].join(' · ')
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
  late final GoldHoldingDraft _gold;
  final _id = newFormId('valuation-');
  DateTime _date = DateTime.now();
  bool _edited = false;
  String _error = '';

  @override
  void initState() {
    super.initState();
    _gold = GoldHoldingDraft(
      ref.read(bookControllerProvider).goldHolding(widget.account),
    );
  }

  @override
  void dispose() {
    _amount.dispose();
    _gold.dispose();
    super.dispose();
  }

  bool get _digital =>
      widget.account.goldInvestmentType == GoldInvestmentType.digital;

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
    final saved = app.saveInvestmentValuation(
      item,
      updateBalance: apply,
      goldHolding: widget.account.hasGoldWeight
          ? _gold.build(digital: _digital)
          : null,
    );
    if (saved) {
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
        if (widget.account.hasGoldWeight) ...[
          GoldValueFields(
            draft: _gold,
            digital: _digital,
            // The price is today's, so it says nothing about an earlier day.
            value: DateUtils.isSameDay(_date, DateTime.now()) ? _amount : null,
            onChanged: () => setState(() => _edited = true),
          ),
          const SizedBox(height: K.s3),
        ],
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

/// Growth is only as good as the last valuation.
class _StaleCard extends StatelessWidget {
  const _StaleCard(this.stats, this.stale);
  final _Stats stats;
  final List<InvestmentWorth> stale;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle(
        'Values to check',
        subtitle: 'Add what these are worth now to keep their growth right.',
      ),
      for (final w in stale)
        MenuRow(
          icon: accountIcon(w.account.icon),
          title: w.account.name,
          subtitle: w.lastValued == null
              ? 'Not valued yet'
              : 'Last valued ${fullDate(w.lastValued!)}',
          onTap: () => _updateInvestment(context, stats, w.account),
        ),
    ],
  );
}
