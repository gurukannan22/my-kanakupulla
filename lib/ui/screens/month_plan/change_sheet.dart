part of 'month_plan_screen.dart';

/// Tries another amount for one line and shows what it does to the month.
/// Nothing is kept until "Use in my plan", and no record is ever added.
Future<void> _openChange(
  BuildContext context,
  AppController app,
  MonthPlanView view,
  MonthLine? line,
) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  sheetAnimationStyle: sheetStyleOf(context),
  builder: (_) => PageTint.scope(
    color: AppFeature.budgets.color,
    child: _ChangeSheet(app, view, line),
  ),
);

class _ChangeSheet extends StatefulWidget {
  const _ChangeSheet(this.app, this.view, this.line);
  final AppController app;
  final MonthPlanView view;
  final MonthLine? line;

  @override
  State<_ChangeSheet> createState() => _ChangeSheetState();
}

class _ChangeSheetState extends State<_ChangeSheet> {
  late MonthLine? _line = widget.line;
  late final _amount = TextEditingController(text: _start(widget.line));
  bool _everyMonth = false;
  String? _error;

  /// Hidden amounts stay hidden, so the field starts empty then.
  String _start(MonthLine? line) => line == null || !widget.app.showBalance
      ? ''
      : groupAmountText(rupeeInput(line.amount)) ?? '';

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  int? get _typed => parseRupees(_amount.text, allowZero: true);

  void _by(int paise) {
    final next = (_typed ?? _line!.amount) + paise;
    setState(() {
      _error = null;
      final text = rupeeInput(next < 0 ? 0 : next);
      _amount.text = groupAmountText(text) ?? _amount.text;
    });
  }

  void _use() {
    final amount = _typed;
    if (amount == null) {
      setState(() => _error = 'Enter an amount');
      return;
    }
    _save(amount);
  }

  void _save(int? amount) {
    widget.app.changeMonthPlans(
      widget.app.monthPlans.withAmount(
        monthKey(widget.view.month),
        _line!.key,
        amount,
        everyMonth: _everyMonth,
      ),
      widget.view.month,
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => KeyboardPadding(
    child: SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(K.pad, 0, K.pad, K.s4),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(K.rowPad, 0, K.rowPad, K.s3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Semantics(
                    header: true,
                    child: Text('Try a change', style: K.h2),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _line == null
                        ? 'Pick what you want to change.'
                        : 'See what it does to your month. No record is added.',
                    style: K.small,
                  ),
                ],
              ),
            ),
            if (_line case final line?) ..._change(line) else ..._choices(),
          ],
        ),
      ),
    ),
  );

  List<Widget> _choices() {
    final open = [
      for (final line in widget.view.lines)
        if (!line.settled) line,
    ];
    return [
      if (open.isEmpty)
        const Notice('Everything in this month is already done.'),
      for (final line in open)
        MenuRow(
          icon: Icons.tune_rounded,
          leading: _LineIcon(line),
          title: line.title,
          subtitle: widget.app.showBalance ? money(line.amount) : K.masked,
          onTap: () => setState(() {
            _line = line;
            _amount.text = _start(line);
          }),
        ),
    ];
  }

  List<Widget> _change(MonthLine line) {
    final shown = widget.app.showBalance;
    final tried = _typed == null
        ? widget.view
        : widget.view.withLine(line.withAmount(_typed!));
    final left = tried.left, was = widget.view.left;
    String words(int amount) =>
        amount < 0 ? '${money(-amount)} short' : money(amount);
    final name = monthName(widget.view.month.month);
    return [
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
        child: Row(
          children: [
            _LineIcon(line),
            const SizedBox(width: 14),
            Expanded(child: Text(line.title, style: K.title)),
          ],
        ),
      ),
      const SizedBox(height: K.s3),
      AmountField(
        controller: _amount,
        labelText: 'Amount in $name',
        errorText: _error,
        helperText: line.done > 0 && shown
            ? '${money(line.done)} is already recorded, so it can’t go below that.'
            : null,
        onChanged: (_) => setState(() => _error = null),
      ),
      const SizedBox(height: K.s3),
      Row(
        children: [
          for (final (i, (label, by)) in const [
            ('− ₹1,000', -100000),
            ('+ ₹1,000', 100000),
            ('+ ₹5,000', 500000),
          ].indexed) ...[
            if (i > 0) const SizedBox(width: K.s2),
            Expanded(
              child: SoftButton(label: label, onPressed: () => _by(by)),
            ),
          ],
        ],
      ),
      const SizedBox(height: K.s5),
      Semantics(
        liveRegion: true,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: AdaptivePair(
            primary: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  left < 0 && shown ? 'Short in $name' : 'Left in $name',
                  style: K.small,
                ),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    shown ? money(left.abs()) : K.masked,
                    style: K.h1.copyWith(
                      color: left < 0 && shown ? K.destructive : null,
                    ),
                  ),
                ),
              ],
            ),
            secondary: Text(
              shown && left != was ? 'was ${words(was)}' : '',
              style: K.small,
            ),
          ),
        ),
      ),
      const SizedBox(height: K.s3),
      if (shown) ...[_PlanBar(tried.totals), const SizedBox(height: K.s3)],
      _PlanKey(tried.totals, shown: shown),
      const SizedBox(height: K.s4),
      Segmented<bool>(
        options: {false: 'Only $name', true: 'Every month'},
        value: _everyMonth,
        onChanged: (value) => setState(() => _everyMonth = value),
      ),
      if (line.changedTo != null)
        TextButton(
          onPressed: () => _save(null),
          child: Text(
            shown
                ? 'Go back to ${money(line.usual)}'
                : 'Go back to the app’s amount',
          ),
        ),
      const SizedBox(height: K.s4),
      AdaptivePair(
        even: true,
        primary: SoftButton(
          label: 'Discard',
          onPressed: () => Navigator.pop(context),
        ),
        secondary: FilledButton(
          onPressed: _use,
          child: const Text('Use in my plan'),
        ),
      ),
    ];
  }
}
