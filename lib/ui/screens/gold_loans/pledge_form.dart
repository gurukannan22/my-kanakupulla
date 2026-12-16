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
  Widget build(BuildContext context) {
    final renewalMode = widget.loan != null;
    final assetAccounts = ref
        .watch(bookStateProvider)
        .controller
        .activeAccounts
        .where((a) => a.kind == AccountKind.asset)
        .toList();

    return SubPage(
      title: renewalMode ? 'Renew pledge' : 'Add gold pledge',
      subtitle: widget.loan?.title,
      children: [
        if (!renewalMode) ...[
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 9),
            child: Eyebrow('PLEDGE DETAILS'),
          ),
          KCard(
            borderColor: K.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _field('Borrower', (s) => borrower = s, initial: borrower),
                InkWell(
                  borderRadius: BorderRadius.circular(K.rSm),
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
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 12,
                    ),
                    margin: const EdgeInsets.only(bottom: 12),
                    decoration: BoxDecoration(
                      color: K.soft,
                      borderRadius: BorderRadius.circular(K.rSm),
                      border: Border.all(color: K.border),
                    ),
                    child: Row(
                      children: [
                        if (lender.isEmpty)
                          Icon(
                            Icons.account_balance_outlined,
                            size: 24,
                            color: K.muted,
                          )
                        else
                          ProductBadge.pledge(lender, size: 32),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text('Bank or lender', style: K.small),
                              const SizedBox(height: 2),
                              Text(
                                lender.isEmpty
                                    ? 'Choose bank or lender'
                                    : lender,
                                style: K.bodyStrong.copyWith(
                                  color: lender.isEmpty ? K.muted : K.text,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Icon(Icons.chevron_right_rounded, color: K.muted),
                      ],
                    ),
                  ),
                ),
                if (customLender)
                  _field('Lender name', (s) => lender = s, initial: lender),
                _field(
                  'Pledge reference (optional)',
                  (s) => reference = s,
                  initial: reference,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const Padding(
            padding: EdgeInsets.only(left: 4, bottom: 9),
            child: Eyebrow('PLEDGED GOLD'),
          ),
          KCard(
            borderColor: K.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < pieces.length; i++) ...[
                  if (i > 0) const Divider(height: 20),
                  Column(
                    key: ObjectKey(pieces[i]),
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text('Item ${i + 1}', style: K.label),
                          ),
                          if (pieces.length > 1)
                            TextButton(
                              onPressed: () =>
                                  setState(() => pieces.removeAt(i)),
                              child: Text(
                                'Remove item',
                                style: TextStyle(color: K.destructive),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      _field(
                        'Pledged item',
                        (s) => pieces[i].name = s,
                        initial: pieces[i].name,
                      ),
                      _field(
                        'Weight (g)',
                        (s) => pieces[i].weight = s,
                        initial: pieces[i].weight,
                        numeric: true,
                      ),
                    ],
                  ),
                ],
                Align(
                  alignment: Alignment.centerLeft,
                  child: TextButton.icon(
                    icon: const Icon(Icons.add),
                    onPressed: () => setState(() => pieces.add(_PieceDraft())),
                    label: const Text('Add another item'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
        ],
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 9),
          child: Eyebrow('BALANCES & RATE'),
        ),
        KCard(
          borderColor: K.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (!renewalMode) ...[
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
                const Divider(height: 1),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Use balances from a later receipt'),
                  value: laterReceipt,
                  onChanged: (v) => setState(() {
                    laterReceipt = v;
                    start = originated;
                  }),
                ),
                const SizedBox(height: 8),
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
              _field(
                'Annual interest (%)',
                (s) => rate = s,
                initial: rate,
                numeric: true,
              ),
              if (renewalMode) ...[
                _field(
                  'Renewal fee paid on receipt (₹)',
                  (s) => setState(() => paidFee = s),
                  initial: paidFee,
                  numeric: true,
                ),
                if ((parseRupees(paidFee) ?? 0) > 0) ...[
                  SheetSelectField<String>(
                    value: feeAccount,
                    labelText: 'Fee paid from',
                    options: [
                      for (final a in assetAccounts)
                        SheetSelectOption(
                          value: a.id,
                          label: a.name,
                          searchText: a.bankDetails?.bankName,
                          child: AccountLabel(a),
                        ),
                    ],
                    onChanged: (v) => setState(() => feeAccount = v),
                  ),
                  const SizedBox(height: 12),
                ],
              ],
              _field(
                'Expected renewal fee (₹)',
                (s) => fee = s,
                initial: fee,
                numeric: true,
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const Padding(
          padding: EdgeInsets.only(left: 4, bottom: 9),
          child: Eyebrow('DATES & TERMS'),
        ),
        KCard(
          borderColor: K.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (renewalMode || laterReceipt) ...[
                _dateField(
                  context,
                  renewalMode ? 'Renewal start date' : 'Receipt date',
                  start,
                  (d) => setState(() {
                    start = d;
                    if (renewalMode) {
                      renew = pledgeRenewal(d);
                      due = renew;
                    }
                  }),
                  first: renewalMode ? null : originated,
                  last: _today,
                ),
                const Divider(height: 1),
              ],
              _dateField(
                context,
                'Interest due',
                due,
                (d) => setState(() => due = d),
                first: start,
              ),
              const Divider(height: 1),
              _dateField(
                context,
                'Renew by',
                renew,
                (d) => setState(() => renew = d),
                first: start,
              ),
              const SizedBox(height: 8),
              _field(
                'Repayment terms (optional)',
                (s) => note = s,
                initial: note,
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Notice(
          'Estimates use simple interest on the outstanding principal and a 365-day year.',
        ),
        if (error.isNotEmpty) ...[
          const SizedBox(height: 12),
          Notice(error, tone: K.badgeRed, icon: Icons.error_outline_rounded),
        ],
        const SizedBox(height: 18),
        FilledButton(onPressed: save, child: const Text('Save pledge')),
      ],
    );
  }
}
