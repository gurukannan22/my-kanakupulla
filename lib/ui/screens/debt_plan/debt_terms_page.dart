part of 'debt_plan_screen.dart';

/// The rate and regular payment the plan uses for one debt.
class DebtTermsPage extends ConsumerStatefulWidget implements TintedPage {
  const DebtTermsPage(this.debt, {super.key});
  final OwedDebt debt;

  @override
  Color pageTint(BuildContext context) => AppFeature.debtPlan.color;

  @override
  ConsumerState<DebtTermsPage> createState() => _DebtTermsPageState();
}

class _DebtTermsPageState extends ConsumerState<DebtTermsPage> {
  final _form = GlobalKey<FormState>();
  late final _plan = ref.read(bookControllerProvider).debtPlan;
  late final _startRate = switch (_plan.rates[widget.debt.id]) {
    null => '',
    final bps when bps % 100 == 0 => '${bps ~/ 100}',
    final bps => (bps / 100).toStringAsFixed(2),
  };
  late final _startPayment = switch (_plan.payments[widget.debt.id]) {
    null => '',
    final paise => rupeeInput(paise),
  };
  late final _rate = TextEditingController(text: _startRate);
  late final _payment = TextEditingController(text: _startPayment);
  late bool _included = widget.debt.included;

  @override
  void dispose() {
    _rate.dispose();
    _payment.dispose();
    super.dispose();
  }

  bool get _hasEdits =>
      _rate.text != _startRate ||
      _payment.text.replaceAll(',', '') != _startPayment ||
      _included != widget.debt.included;

  void _save(AppController app) {
    if (!validateVisibleFields(_form)) return;
    final id = widget.debt.id, plan = app.debtPlan;
    app.saveDebtPlan(
      plan.withDebt(
        id,
        rate: _rate.text.trim().isEmpty ? null : parseDepositRate(_rate.text),
        payment: parseRupees(_payment.text, allowZero: true),
        include: _included == widget.debt.included
            ? plan.included[id]
            : _included,
      ),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final d = widget.debt;
    String shown(int paise) => app.showBalance ? _rupees(paise) : K.masked;
    final card = d.source == DebtSource.card;
    return FormPage(
      formKey: _form,
      title: d.name,
      subtitle: null,
      hero: HeaderFigure(
        label: 'You owe',
        figure: Text(shown(d.owed), style: K.heroAmount),
        note: d.interest > 0
            ? 'Principal ${shown(d.principal)} · Interest ${shown(d.interest)}'
            : null,
      ),
      saveLabel: 'Save',
      hasEdits: _hasEdits,
      onChanged: () => setState(() {}),
      onSave: () => _save(app),
      children: [
        if (d.source == DebtSource.pledge) ...[
          DetailRow('Interest rate', '${_percent(d.rateBps)} a year'),
          DetailRow('Interest due by renewal', fullDate(d.due!)),
        ] else ...[
          TextFormField(
            controller: _rate,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Interest rate a year',
              suffixText: '%',
              helperMaxLines: 4,
              helperText: d.rateAssumed && card
                  ? 'Using ${_percent(d.rateBps)}, which many cards charge. Your statement shows a monthly rate: 3.75% a month is 45% a year.'
                  : d.rateAssumed
                  ? 'Using ${_percent(d.rateBps)} until you enter it. Your loan papers or lender’s app show it.'
                  : null,
            ),
            validator: (value) =>
                (value ?? '').trim().isNotEmpty &&
                    parseDepositRate(value!) == null
                ? 'Enter a rate from 0 to 100 with up to two decimals'
                : null,
          ),
        ],
        const SizedBox(height: K.s3),
        AmountField(
          controller: _payment,
          labelText: card ? 'Minimum each month' : 'Regular monthly payment',
          helperText: d.paymentAssumed
              ? 'Using ${shown(d.payment)}, about 5% of what you owe.'
              : d.payment > 0 && _startPayment.isEmpty
              ? switch (d.source) {
                  DebtSource.pledge =>
                    'Using ${shown(d.payment)} from this pledge’s payoff plan.',
                  DebtSource.person =>
                    d.overdue
                        ? 'Overdue since ${fullDate(d.due!)}. Using all that is left.'
                        : 'Using ${shown(d.payment)}, to finish by ${fullDate(d.due!)}.',
                  _ => 'Using ${shown(d.payment)} from Planned payments.',
                }
              : 'Leave empty if there is no fixed payment.',
          validator: (value) =>
              (value ?? '').trim().isNotEmpty &&
                  parseRupees(value!, allowZero: true) == null
              ? 'Enter an amount'
              : null,
        ),
        const SizedBox(height: K.s2),
        SwitchListTile(
          value: _included,
          onChanged: (v) => setState(() => _included = v),
          title: const Text('Include in the plan'),
          subtitle: card
              ? const Text('Leave it out if you pay the full bill every month.')
              : null,
        ),
        const SizedBox(height: K.s2),
        MenuRow(
          icon: _icon(d),
          leading: _DebtBadge(d, app),
          title: 'Open ${d.name}',
          subtitle: 'See its records or add a payment',
          trailing: const RowChevron(),
          onTap: () => _openDebt(context, app, d),
        ),
      ],
    );
  }
}
