part of 'gold_loans_screen.dart';

class _PledgeForm extends ConsumerStatefulWidget {
  const _PledgeForm({this.loan});
  final GoldLoan? loan;
  @override
  ConsumerState<_PledgeForm> createState() => _PledgeFormState();
}

class _PledgeFormState extends ConsumerState<_PledgeForm> {
  String paidFee = '0';
  String? feeAccount;
  String borrower = '',
      lender = '',
      branch = '',
      reference = '',
      item = '',
      principal = '',
      unpaid = '0',
      rate = '',
      fee = '0',
      note = '',
      error = '';
  DateTime start = _today,
      due = _today,
      renew = DateTime(_today.year + 1, _today.month, _today.day);
  @override
  void initState() {
    super.initState();
    final term = widget.loan?.terms.last;
    if (term != null) {
      rate = (term.rateBps / 100).toString();
      fee = (term.fee / 100).toString();
      note = term.note;
    }
  }

  void save() {
    final app = ref.read(bookControllerProvider), loan = widget.loan;
    final bps = parseRupees(rate, allowZero: true),
        charge = parseRupees(fee, allowZero: true);
    final actualFee = parseRupees(paidFee, allowZero: true);
    final amount = parseRupees(principal),
        interest = parseRupees(unpaid, allowZero: true);
    if (bps == null ||
        bps > 10000 ||
        charge == null ||
        actualFee == null ||
        (actualFee > 0 && feeAccount == null) ||
        due.isBefore(start) ||
        renew.isBefore(start)) {
      setState(
        () => error = 'Enter an annual rate from 0–100%, a valid fee and dates on or after the receipt.',
      );
      return;
    }
    final term = PledgeTerms(
      start,
      bps,
      due,
      renew,
      fee: charge,
      paidFee: actualFee,
      feeAccount: feeAccount,
      note: note.trim(),
    );
    if (loan == null &&
        (amount == null ||
            interest == null ||
            borrower.trim().isEmpty ||
            lender.trim().isEmpty)) {
      setState(
        () => error = 'Enter the borrower, lender, opening principal and unpaid interest.',
      );
      return;
    }
    final ok = loan == null
        ? app.createGoldLoan(
            GoldLoan(
              id: 'gold-loan-${DateTime.now().microsecondsSinceEpoch}',
              borrower: borrower.trim(),
              lender: lender.trim(),
              branch: branch.trim(),
              reference: reference.trim(),
              item: item.trim(),
              opening: amount!,
              unpaid: interest!,
              terms: [term],
            ),
          )
        : app.renewGoldLoan(loan, term);
    if (ok) {
      if (loan != null) _cancelReminder(ref, loan);
      Navigator.pop(context);
    } else {
      setState(
        () => error = 'Check the dates. Renewal must follow the previous terms and include all recorded payments.',
      );
    }
  }

  @override
  Widget build(BuildContext context) => SubPage(
    title: widget.loan == null ? 'Add gold pledge' : 'Renew pledge',
    children: [
      if (widget.loan == null) ...[
        _field('Borrower', (s) => borrower = s),
        _field('Lender', (s) => lender = s),
        _field('Branch (optional)', (s) => branch = s),
        _field('Pledge reference (optional)', (s) => reference = s),
        _field('Item or weight (optional)', (s) => item = s),
        _field('Principal on receipt (₹)', (s) => principal = s, numeric: true),
        _field(
          'Unpaid interest on receipt (₹)',
          (s) => unpaid = s,
          initial: unpaid,
          numeric: true,
        ),
      ],
      _dateField(
        context,
        'Receipt date',
        start,
        (d) => setState(() => start = d),
        last: _today,
      ),
      _field(
        'Annual interest (%)',
        (s) => rate = s,
        initial: rate,
        numeric: true,
      ),
      if (widget.loan != null) ...[
        _field(
          'Renewal fee paid on receipt (₹)',
          (s) => setState(() => paidFee = s),
          initial: paidFee,
          numeric: true,
        ),
        if ((parseRupees(paidFee) ?? 0) > 0)
          DropdownButtonFormField<String>(
            decoration: const InputDecoration(labelText: 'Fee paid from'),
            initialValue: feeAccount,
            items: [
              for (final a
                  in ref
                      .watch(bookStateProvider)
                      .controller
                      .activeAccounts
                      .where((a) => a.kind == AccountKind.asset))
                DropdownMenuItem(value: a.id, child: Text(a.name)),
            ],
            onChanged: (v) => setState(() => feeAccount = v),
          ),
      ],
      _field(
        'Expected renewal fee (₹)',
        (s) => fee = s,
        initial: fee,
        numeric: true,
      ),
      _dateField(
        context,
        'Interest due',
        due,
        (d) => setState(() => due = d),
        first: start,
      ),
      _dateField(
        context,
        'Renew by',
        renew,
        (d) => setState(() => renew = d),
        first: start,
      ),
      _field('Repayment terms (optional)', (s) => note = s, initial: note),
      const Text(
        'Estimates use simple interest on the outstanding principal and a 365-day year.',
      ),
      if (error.isNotEmpty) Notice(error),
      FilledButton(onPressed: save, child: const Text('Save pledge')),
    ],
  );
}
