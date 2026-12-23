part of 'gold_loans_screen.dart';

/// Adds a gold pledge, corrects one, or records its renewal. Every way of
/// adding a gold loan opens this form.
class PledgeForm extends ConsumerStatefulWidget {
  const PledgeForm({
    super.key,
    this.lender = '',
    this.reference = '',
    this.principalPaise,
    this.onOtherLoan,
    this.replacing,
  }) : loan = null,
       editing = false;

  const PledgeForm.renew(GoldLoan this.loan, {super.key})
    : editing = false,
      lender = '',
      reference = '',
      principalPaise = null,
      onOtherLoan = null,
      replacing = null;

  const PledgeForm.edit(GoldLoan this.loan, {super.key})
    : editing = true,
      lender = '',
      reference = '',
      principalPaise = null,
      onOtherLoan = null,
      replacing = null;

  final GoldLoan? loan;
  final bool editing;

  /// Carried over from the loan form or from [replacing].
  final String lender, reference;
  final int? principalPaise;

  /// Shows the loan type, and is called when another type is picked.
  final void Function(
    BuildContext context,
    LoanType type,
    String lender,
    String reference,
  )?
  onOtherLoan;

  /// A plain loan account this pledge takes over from.
  final LedgerAccount? replacing;

  @override
  ConsumerState<PledgeForm> createState() => _PledgeFormState();
}

/// Paise as typed in an amount field: 12 rather than 12.0.
String _typed(int paise) =>
    paise % 100 == 0 ? '${paise ~/ 100}' : (paise / 100).toStringAsFixed(2);

class _PieceDraft {
  _PieceDraft([this.name = '', this.weight = '']);
  String name, weight;
}

class _PledgeFormState extends ConsumerState<PledgeForm> {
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
      firstRate = '',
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
    lender = widget.lender;
    customLender = lender.isNotEmpty && !isKnownBank(lender);
    reference = widget.reference;
    if (widget.principalPaise case final paise?) principal = _typed(paise);
    final loan = widget.loan;
    if (loan == null) return;
    final term = loan.terms.last;
    rate = _typed(term.rateBps);
    fee = _typed(term.fee);
    note = term.note;
    if (!widget.editing) return;
    borrower = loan.borrower;
    lender = loan.lender;
    customLender = !isKnownBank(lender);
    reference = loan.reference;
    principal = _typed(loan.opening);
    unpaid = _typed(loan.unpaid);
    firstRate = _typed(loan.terms.first.rateBps);
    originated = DateUtils.dateOnly(loan.startDate);
    start = DateUtils.dateOnly(loan.terms.first.start);
    laterReceipt = start != originated;
    due = DateUtils.dateOnly(term.interestDue);
    renew = DateUtils.dateOnly(term.renewal);
    if (loan.pieces.isNotEmpty) {
      pieces
        ..clear()
        ..addAll([
          for (final p in loan.pieces)
            _PieceDraft(
              p.name,
              (p.mg / 1000)
                  .toStringAsFixed(3)
                  .replaceFirst(RegExp(r'\.?0+$'), ''),
            ),
        ]);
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
    if ((loan == null || widget.editing) &&
        (amount == null ||
            interest == null ||
            borrower.trim().isEmpty ||
            lender.trim().isEmpty)) {
      setState(
        () => error = 'Enter the borrower, lender, opening principal and unpaid interest.',
      );
      return;
    }
    final items = [
      for (final p in entries)
        (name: p.name.trim(), mg: parseGoldWeight(p.weight)!),
    ];
    if (loan != null && widget.editing) {
      final opened = parseRupees(firstRate, allowZero: true);
      if (_renewed && opened == null) {
        setState(() => error = 'Enter the annual rate before the renewal.');
        return;
      }
      final saved = app.editGoldLoan(
        loan,
        loan.corrected(
          borrower: borrower.trim(),
          lender: lender.trim(),
          reference: reference.trim(),
          started: originated,
          pieces: items,
          opening: amount!,
          unpaid: interest!,
          terms: [
            for (final (i, old) in loan.terms.indexed)
              if (i == loan.terms.length - 1)
                PledgeTerms(
                  i == 0 ? start : old.start,
                  bps,
                  due,
                  renew,
                  fee: charge,
                  paidFee: old.paidFee,
                  feeAccount: old.feeAccount,
                  note: note.trim(),
                )
              else if (i == 0)
                PledgeTerms(
                  start,
                  opened!,
                  old.interestDue,
                  old.renewal,
                  fee: old.fee,
                  paidFee: old.paidFee,
                  feeAccount: old.feeAccount,
                  note: old.note,
                )
              else
                old,
          ],
        ),
      );
      if (!saved) {
        setState(
          () => error = 'Check the principal and dates. They must fit the payments and renewals already recorded.',
        );
        return;
      }
      if (renew != DateUtils.dateOnly(loan.terms.last.renewal)) {
        _cancelReminder(ref, loan);
      }
      Navigator.pop(context);
      return;
    }
    final ok = loan == null
        ? app.createGoldLoan(
            replacing: widget.replacing,
            GoldLoan(
              id: 'gold-loan-${DateTime.now().microsecondsSinceEpoch}',
              borrower: borrower.trim(),
              lender: lender.trim(),
              started: originated,
              pieces: items,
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
    } else if (loan == null) {
      setState(
        () => error = 'Check the dates. The loan cannot start in the future.',
      );
    } else {
      setState(
        () => error = 'Check the dates. Renewal must follow the previous terms and include all recorded payments.',
      );
    }
  }

  bool get _renewed => (widget.loan?.terms.length ?? 1) > 1;

  Future<void> _delete(GoldLoan loan) async {
    final app = ref.read(bookControllerProvider);
    if (app.goldLoanDeletionBlock(loan) case final reason?) {
      setState(() => error = reason);
      return;
    }
    final confirmed = await showSnappyDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Delete this pledge?'),
        content: Text('${loan.title} and its account will be removed.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: K.destructive),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (app.deleteGoldLoan(loan)) {
      _cancelReminder(ref, loan);
      Navigator.pop(context);
    }
  }

  @override
  Widget build(BuildContext context) {
    final editing = widget.editing;
    final renewalMode = widget.loan != null && !editing;
    final assetAccounts = ref
        .watch(bookStateProvider)
        .controller
        .activeAccounts
        .where((a) => a.kind == AccountKind.asset)
        .toList();

    return SubPage(
      title: editing
          ? 'Edit pledge'
          : renewalMode
          ? 'Renew pledge'
          : 'Add gold pledge',
      subtitle: widget.loan?.title,
      children: [
        if (widget.onOtherLoan case final other?) ...[
          LoanTypeField(
            value: LoanType.gold,
            onChanged: (type) {
              if (type != null && type != LoanType.gold) {
                other(context, type, lender, reference);
              }
            },
          ),
          const SizedBox(height: 20),
        ],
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
                PressInk(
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
                    if (editing) {
                      if (!laterReceipt || start.isBefore(d)) start = d;
                      return;
                    }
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
              if (editing && _renewed)
                _field(
                  'Annual interest before renewal (%)',
                  (s) => firstRate = s,
                  initial: firstRate,
                  numeric: true,
                ),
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
        if (widget.loan case final loan? when editing) ...[
          const SizedBox(height: 10),
          TextButton(
            style: TextButton.styleFrom(foregroundColor: K.destructive),
            onPressed: () => _delete(loan),
            child: const Text('Delete pledge'),
          ),
        ],
      ],
    );
  }
}
