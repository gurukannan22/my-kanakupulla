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
    final sources = app.activeAccounts.where(
      (a) => a.kind == AccountKind.asset,
    );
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
        _field('Paid by', (s) => payer = s, initial: payer),
        DropdownButtonFormField<String>(
          decoration: const InputDecoration(labelText: 'Paying account'),
          initialValue: account,
          items: [
            for (final a in sources)
              DropdownMenuItem(value: a.id, child: Text(a.name)),
          ],
          onChanged: (v) => setState(() {
            account = v;
            matchId = null;
          }),
        ),
        _field(
          'Actual interest paid (₹, optional)',
          (s) => setState(() => interest = s),
          numeric: true,
        ),
        if (split != null && split <= amount)
          Text(
            'Interest ${_value(app, split)} · Principal ${_value(app, amount - split)}',
          ),
        if (matches.isNotEmpty)
          DropdownButtonFormField<String>(
            key: ValueKey((account, amount, date)),
            decoration: const InputDecoration(labelText: 'Existing bank debit'),
            items: [
              for (final m in matches)
                DropdownMenuItem(value: m.id, child: Text(m.title)),
              const DropdownMenuItem(
                value: 'separate',
                child: Text('Record separate payment'),
              ),
            ],
            onChanged: (v) => setState(() => matchId = v),
          ),
        if (split != null && amount > 0 && amount - split == balance.principal)
          CheckboxListTile(
            value: settled,
            onChanged: (v) => setState(() => settled = v ?? false),
            title: const Text('Lender confirmed full settlement'),
          ),
        if (match == null && available != null && amount > available)
          Notice(
            'Payment exceeds the recorded balance by ${_value(app, amount - available)}.',
          ),
        if (warnings.isNotEmpty) PaymentShortfallCard(warnings.first),
        if (error.isNotEmpty) Notice(error),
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
