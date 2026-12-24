part of 'gold_loans_screen.dart';

class _PaymentForm extends ConsumerStatefulWidget implements TintedPage {
  const _PaymentForm(this.id);
  final String id;
  @override
  Color pageTint(BuildContext context) => AppFeature.goldLoans.color;

  @override
  ConsumerState<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends ConsumerState<_PaymentForm> {
  final _amount = TextEditingController();
  bool settled = false;
  String total = '', interest = '', payer = 'Me', error = '';
  String? account, matchId;
  DateTime date = _today;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller,
        loan = app.goldLoans.where((l) => l.id == widget.id).firstOrNull;
    if (loan == null) {
      return const SubPage(title: 'Pledge unavailable', children: []);
    }
    final balance = loan.balance(date), amount = parseRupees(total) ?? 0;
    final split = interest.trim().isEmpty
        ? math.min(amount, balance.interest)
        : parseRupees(interest, allowZero: true);
    final sources = app.activeAccounts
        .where((a) => a.kind == AccountKind.asset)
        .toList();
    final matches = app.goldDebitMatches(account ?? '', amount, date);
    final match = matches.where((m) => m.id == matchId).firstOrNull;
    final source = sources.where((a) => a.id == account).firstOrNull;
    final available = source == null
        ? null
        : accountBalance(
            source,
            app.transactions.where(
              (t) => !DateUtils.dateOnly(t.date).isAfter(_today),
            ),
          );
    final warnings = account == null
        ? <PaymentShortfall>[]
        : app.paymentShortfalls(
            account: account,
            extra: match != null ? 0 : amount,
          );

    final covered = warnings.isEmpty || match != null
        ? 0
        : app.coveredExtraPayment(account!, amount);

    void setTotal(String value) => setState(() {
      total = value;
      matchId = null;
    });

    void save() {
      if (account == null ||
          split == null ||
          !app.payGoldLoan(
            loan,
            from: account!,
            payer: payer,
            date: date,
            amount: amount,
            interest: split,
            match: match,
            separate: matchId == 'separate',
            settled: settled && amount - split == balance.principal,
          )) {
        setState(
          () => error = 'Check the amount, payer, account and receipt split. Choose a matching debit if shown.',
        );
        return;
      }
      final after = app.goldLoans
          .firstWhere((l) => l.id == loan.id)
          .balance(_today);
      if (after.principal + after.interest == 0) {
        _cancelReminder(ref, loan);
      }
      Navigator.pop(context);
    }

    return SubPage(
      title: 'Loan payment',
      subtitle: loan.title,
      hero: HeaderFigure(
        label: 'Balance on ${fullDate(date)}',
        figure: Text(
          _value(app, balance.principal + balance.interest),
          style: K.heroAmount,
        ),
        note:
            'Principal ${_value(app, balance.principal)} · Interest ${_value(app, balance.interest)}',
      ),
      bottom: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (error.isNotEmpty) ...[
            Notice(error, tone: K.badgeRed, icon: Icons.error_outline_rounded),
            const SizedBox(height: K.s2),
          ],
          FilledButton(onPressed: save, child: const Text('Record payment')),
        ],
      ),
      children: [
        const SectionTitle('Payment details'),
        Padding(
          padding: const EdgeInsets.only(bottom: 12),
          child: AmountField(
            controller: _amount,
            labelText: 'Payment amount',
            onChanged: setTotal,
          ),
        ),
        _pair(
          _dateField(
            context,
            'Payment date',
            date,
            (d) => setState(() {
              date = d;
              matchId = null;
            }),
            first: loan.terms.first.start,
            last: _today,
          ),
          _field('Paid by', (s) => payer = s, initial: payer),
        ),
        SheetSelectField<String>(
          value: account,
          labelText: 'Paying account',
          options: [
            for (final a in sources)
              SheetSelectOption(
                value: a.id,
                label: a.name,
                searchText: a.bankDetails?.bankName,
                child: AccountLabel(a),
              ),
          ],
          onChanged: (v) => setState(() {
            account = v;
            matchId = null;
          }),
        ),
        const SizedBox(height: 12),
        _field(
          'Actual interest paid (optional)',
          (s) => setState(() => interest = s),
          amount: true,
        ),
        if (split != null && split <= amount && amount > 0) ...[
          const SectionTitle('Payment split preview'),
          Padding(
            padding: const EdgeInsets.fromLTRB(K.rowPad, 0, K.rowPad, K.s1),
            child: ExcludeSemantics(
              child: SizedBox(
                height: 12,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 3,
                  children: [
                    for (final (part, color) in [
                      (split, K.destructive),
                      (amount - split, context.tint),
                    ])
                      if (part > 0)
                        Expanded(
                          flex: math.max(1, part * 1000 ~/ amount),
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                  ],
                ),
              ),
            ),
          ),
          ...divided([
            DetailRow('Interest', _value(app, split)),
            DetailRow('Principal', _value(app, amount - split)),
          ]),
          const SizedBox(height: K.s3),
        ],
        if (matches.isNotEmpty) ...[
          const SectionTitle('Match bank debit'),
          RadioGroup<String>(
            groupValue: matchId,
            onChanged: (v) => setState(() => matchId = v),
            child: Column(
              children: [
                const RadioListTile<String>(
                  value: 'separate',
                  title: Text('Record separate payment'),
                ),
                for (final m in matches)
                  RadioListTile<String>(
                    value: m.id,
                    title: const Text('Existing bank debit'),
                    subtitle: Text('${m.title} · ${dayMonth(m.date)}'),
                    secondary: MoneyLabel(
                      _value(app, m.amountPaise),
                      style: K.title,
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (split != null && amount > 0 && amount - split == balance.principal)
          SwitchListTile(
            value: settled,
            onChanged: (v) => setState(() => settled = v),
            title: const Text('Lender confirmed full settlement'),
          ),
        if (match == null && available != null && amount > available) ...[
          const SizedBox(height: K.s3),
          Notice(
            'Payment exceeds the recorded balance by ${_value(app, amount - available)}.',
            tone: K.noticeWarn,
            icon: Icons.warning_amber_rounded,
          ),
        ],
        if (warnings.isNotEmpty) ...[
          const SizedBox(height: K.s3),
          PaymentShortfallCard(warnings.first),
          if (covered > 0 && covered < amount)
            TextButton(
              onPressed: () {
                _amount.text = rupeeInput(covered);
                setTotal(_amount.text);
              },
              child: Text('Pay ${_value(app, covered)} to stay covered'),
            ),
        ],
      ],
    );
  }
}
