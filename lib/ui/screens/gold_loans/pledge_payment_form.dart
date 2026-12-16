part of 'gold_loans_screen.dart';

class _PaymentForm extends ConsumerStatefulWidget {
  const _PaymentForm(this.id);
  final String id;
  @override
  ConsumerState<_PaymentForm> createState() => _PaymentFormState();
}

class _PaymentFormState extends ConsumerState<_PaymentForm> {
  bool settled = false;
  String total = '', interest = '', payer = 'Me', error = '';
  String? account, matchId;
  DateTime date = _today;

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

    return SubPage(
      title: 'Loan payment',
      subtitle: loan.title,
      children: [
        KCard(
          borderColor: K.border,
          child: _ResponsivePair(
            primary: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Balance on ${calendarDate(date)}', style: K.small),
                const SizedBox(height: 2),
                MoneyLabel(
                  _value(app, balance.principal + balance.interest),
                  style: K.h2,
                ),
              ],
            ),
            secondaryBuilder: (stacked) => Column(
              crossAxisAlignment: stacked
                  ? CrossAxisAlignment.start
                  : CrossAxisAlignment.end,
              children: [
                Text(
                  'Principal ${_value(app, balance.principal)}',
                  style: K.small,
                ),
                const SizedBox(height: 2),
                Text(
                  'Interest ${_value(app, balance.interest)}',
                  style: K.small,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 9),
          child: Eyebrow('PAYMENT DETAILS'),
        ),
        KCard(
          borderColor: K.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _field(
                'Payment amount (₹)',
                (s) => setState(() {
                  total = s;
                  matchId = null;
                }),
                numeric: true,
              ),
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
              const SizedBox(height: 8),
              _field('Paid by', (s) => payer = s, initial: payer),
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
                'Actual interest paid (₹, optional)',
                (s) => setState(() => interest = s),
                numeric: true,
              ),
            ],
          ),
        ),
        if (split != null && split <= amount && amount > 0) ...[
          const SizedBox(height: 14),
          KCard(
            color: K.soft,
            borderColor: K.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Payment split preview', style: K.label),
                const SizedBox(height: 8),
                DetailRow('Interest', _value(app, split)),
                const Divider(height: 1),
                DetailRow('Principal', _value(app, amount - split)),
              ],
            ),
          ),
        ],
        if (matches.isNotEmpty) ...[
          const SizedBox(height: 18),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 9),
            child: Eyebrow('MATCH BANK DEBIT'),
          ),
          KCard(
            borderColor: K.border,
            child: SheetSelectField<String>(
              key: ValueKey((account, amount, date)),
              value: matchId,
              labelText: 'Existing bank debit',
              options: [
                for (final m in matches)
                  SheetSelectOption(value: m.id, label: m.title),
                const SheetSelectOption(
                  value: 'separate',
                  label: 'Record separate payment',
                ),
              ],
              onChanged: (v) => setState(() => matchId = v),
            ),
          ),
        ],
        if (split != null &&
            amount > 0 &&
            amount - split == balance.principal) ...[
          const SizedBox(height: 14),
          KCard(
            padding: EdgeInsets.zero,
            borderColor: K.border,
            child: CheckboxListTile(
              value: settled,
              onChanged: (v) => setState(() => settled = v ?? false),
              title: const Text('Lender confirmed full settlement'),
            ),
          ),
        ],
        if (match == null && available != null && amount > available) ...[
          const SizedBox(height: 14),
          Notice(
            'Payment exceeds the recorded balance by ${_value(app, amount - available)}.',
            tone: K.noticeWarn,
            icon: Icons.warning_amber_rounded,
          ),
        ],
        if (warnings.isNotEmpty) ...[
          const SizedBox(height: 14),
          PaymentShortfallCard(warnings.first),
        ],
        if (error.isNotEmpty) ...[
          const SizedBox(height: 14),
          Notice(error, tone: K.badgeRed, icon: Icons.error_outline_rounded),
        ],
        const SizedBox(height: 18),
        FilledButton(
          onPressed: () {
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
          },
          child: const Text('Record payment'),
        ),
      ],
    );
  }
}
