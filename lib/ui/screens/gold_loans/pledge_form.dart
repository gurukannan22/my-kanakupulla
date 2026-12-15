part of 'gold_loans_screen.dart';

class _PledgeForm extends ConsumerStatefulWidget {
  const _PledgeForm({this.loan});
  final GoldLoan? loan;
  @override
  ConsumerState<_PledgeForm> createState() => _PledgeFormState();
}

class _PieceDraft {
  String name = '', weight = '';
}

class _PledgeFormState extends ConsumerState<_PledgeForm> {
  String paidFee = '0';
  String? feeAccount;
  String borrower = '',
      lender = '',
      reference = '',
      principal = '',
      unpaid = '0',
      rate = '',
      fee = '0',
      note = '',
      error = '';
  final pieces = <_PieceDraft>[_PieceDraft()];
  bool customLender = false, laterReceipt = false;
  DateTime originated = _today;
  DateTime start = _today,
      due = pledgeRenewal(_today),
      renew = pledgeRenewal(_today);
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
    final entries = pieces.where(
      (p) => p.name.trim().isNotEmpty || p.weight.trim().isNotEmpty,
    );
    if (entries.any(
      (p) => p.name.trim().isEmpty || parseGoldWeight(p.weight) == null,
    )) {
      setState(
        () => error = 'Enter a name and weight in grams for each pledged item.',
      );
      return;
    }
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
              started: originated,
              pieces: [
                for (final p in entries)
                  (name: p.name.trim(), mg: parseGoldWeight(p.weight)!),
              ],
              reference: reference.trim(),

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
        _field('Borrower', (s) => borrower = s, initial: borrower),
        ListTile(
          title: Text(lender.isEmpty ? 'Choose bank or lender' : lender),
          leading: lender.isEmpty
              ? const Icon(Icons.account_balance_outlined)
              : BankLogo(lender, size: 32),
          onTap: () async {
            final result = await showBankPicker(
              context,
              selected: lender,
              lenders: true,
            );
            if (result != null && mounted) {
              setState(() {
                customLender = result.startsWith(otherBank);
                lender = customLender
                    ? result.substring(otherBank.length)
                    : result;
              });
            }
          },
        ),
        if (customLender)
          _field('Lender name', (s) => lender = s, initial: lender),
        _field(
          'Pledge reference (optional)',
          (s) => reference = s,
          initial: reference,
        ),
        for (final piece in pieces)
          Column(
            key: ObjectKey(piece),
            children: [
              _field(
                'Pledged item',
                (s) => piece.name = s,
                initial: piece.name,
              ),
              _field(
                'Weight (g)',
                (s) => piece.weight = s,
                initial: piece.weight,
                numeric: true,
              ),
              if (pieces.length > 1)
                TextButton(
                  onPressed: () => setState(() => pieces.remove(piece)),
                  child: const Text('Remove item'),
                ),
            ],
          ),
        TextButton.icon(
          icon: const Icon(Icons.add),
          onPressed: () => setState(() => pieces.add(_PieceDraft())),
          label: const Text('Add another item'),
        ),
        _dateField(
          context,
          'Loan start date',
          originated,
          (d) => setState(() {
            originated = d;
            start = d;
            renew = pledgeRenewal(d);
            due = renew;
          }),
          last: _today,
        ),
        SwitchListTile(
          title: const Text('Use balances from a later receipt'),
          value: laterReceipt,
          onChanged: (v) => setState(() {
            laterReceipt = v;
            start = originated;
          }),
        ),

        _field(
          'Principal on receipt (₹)',
          (s) => principal = s,
          initial: principal,
          numeric: true,
        ),
        _field(
          'Unpaid interest on receipt (₹)',
          (s) => unpaid = s,
          initial: unpaid,
          numeric: true,
        ),
      ],
      if (widget.loan != null || laterReceipt)
        _dateField(
          context,
          widget.loan == null ? 'Receipt date' : 'Renewal start date',
          start,
          (d) => setState(() {
            start = d;
            if (widget.loan != null) {
              renew = pledgeRenewal(d);
              due = renew;
            }
          }),
          first: widget.loan == null ? originated : null,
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
