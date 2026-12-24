part of 'gold_loans_screen.dart';

/// Adds a gold pledge, corrects one, or records its renewal. Every way of
/// adding a gold loan opens this form.
class PledgeForm extends ConsumerStatefulWidget implements TintedPage {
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
  Color pageTint(BuildContext context) => AppFeature.goldLoans.color;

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
  final _form = GlobalKey<FormState>();
  bool _edited = false;

  /// Every change to a date or an item counts as an edit.
  void _edit(VoidCallback change) => setState(() {
    _edited = true;
    change();
  });

  String paidFee = '0';
  String? feeAccount;
  String borrower = '',
      lender = '',
      branch = '',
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
    branch = loan.branch;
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
          branch: branch.trim(),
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
        _remindOfRenewal(ref, loan.id);
      }
      Navigator.pop(context);
      return;
    }
    final id = loan?.id ?? 'gold-loan-${DateTime.now().microsecondsSinceEpoch}';
    final ok = loan == null
        ? app.createGoldLoan(
            replacing: widget.replacing,
            GoldLoan(
              id: id,
              borrower: borrower.trim(),
              lender: lender.trim(),
              branch: branch.trim(),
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
      _remindOfRenewal(ref, id);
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
          DialogActions(
            children: [
              FilledButton(
                onPressed: () => Navigator.pop(context, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: K.destructiveFill,
                ),
                onPressed: () => Navigator.pop(context, true),
                child: const Text('Delete'),
              ),
            ],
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

    return FormPage(
      formKey: _form,
      title: editing
          ? 'Edit pledge'
          : renewalMode
          ? 'Renew pledge'
          : 'Add gold pledge',
      subtitle: widget.loan?.title,
      saveLabel: 'Save pledge',
      onSave: save,
      error: error,
      hasEdits: _edited,
      onChanged: () {
        if (!_edited || error.isNotEmpty) {
          setState(() {
            _edited = true;
            error = '';
          });
        }
      },
      actions: [
        if (widget.loan case final loan? when editing)
          IconButton(
            tooltip: 'Delete pledge',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: () => _delete(loan),
          ),
      ],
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
          const SizedBox(height: 12),
        ],
        if (!renewalMode) ...[
          const SectionTitle('Pledge details'),
          _field('Borrower', (s) => borrower = s, initial: borrower),
          _LenderField(
            lender: lender,
            onTap: () async {
              final result = await showBankPicker(
                context,
                selected: lender,
                lenders: true,
              );
              if (result != null && mounted) {
                _edit(() {
                  customLender = result.startsWith(otherBank);
                  lender = customLender
                      ? result.substring(otherBank.length)
                      : result;
                });
              }
            },
          ),
          const SizedBox(height: 12),
          if (customLender)
            _field('Lender name', (s) => lender = s, initial: lender),
          _field('Branch (optional)', (s) => branch = s, initial: branch),
          _field(
            'Pledge reference (optional)',
            (s) => reference = s,
            initial: reference,
          ),
          SectionTitle(
            'Pledged gold',
            action: 'Add another item',
            onAction: () => _edit(() => pieces.add(_PieceDraft())),
          ),
          for (var i = 0; i < pieces.length; i++)
            Row(
              key: ObjectKey(pieces[i]),
              children: [
                Expanded(
                  child: _pair(
                    _field(
                      'Item ${i + 1}',
                      (s) => pieces[i].name = s,
                      initial: pieces[i].name,
                    ),
                    _field(
                      'Weight (g)',
                      (s) => pieces[i].weight = s,
                      initial: pieces[i].weight,
                      numeric: true,
                    ),
                  ),
                ),
                if (pieces.length > 1)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: IconButton(
                      tooltip: 'Remove item',
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => _edit(() => pieces.removeAt(i)),
                    ),
                  ),
              ],
            ),
        ],
        const SectionTitle('Balances & rate'),
        if (!renewalMode) ...[
          _pair(
            _dateField(
              context,
              'Loan start date',
              originated,
              (d) => _edit(() {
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
            _field(
              'Annual interest (%)',
              (s) => rate = s,
              initial: rate,
              numeric: true,
            ),
          ),
          SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(horizontal: K.rowPad),
            title: const Text('Use balances from a later receipt'),
            value: laterReceipt,
            onChanged: (v) => _edit(() {
              laterReceipt = v;
              start = originated;
            }),
          ),
          const SizedBox(height: K.s2),
          _pair(
            _field(
              'Principal on receipt',
              (s) => principal = s,
              initial: principal,
              amount: true,
            ),
            _field(
              'Unpaid interest',
              (s) => unpaid = s,
              initial: unpaid,
              amount: true,
            ),
          ),
        ] else
          _field(
            'Annual interest (%)',
            (s) => rate = s,
            initial: rate,
            numeric: true,
          ),
        if (editing && _renewed)
          _field(
            'Annual interest before renewal (%)',
            (s) => firstRate = s,
            initial: firstRate,
            numeric: true,
          ),
        if (renewalMode) ...[
          _field(
            'Renewal fee paid on receipt',
            (s) => setState(() => paidFee = s),
            initial: paidFee,
            amount: true,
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
              onChanged: (v) => _edit(() => feeAccount = v),
            ),
            const SizedBox(height: 12),
          ],
        ],
        _field(
          'Expected renewal fee',
          (s) => fee = s,
          initial: fee,
          amount: true,
        ),
        const SectionTitle('Dates & terms'),
        if (renewalMode || laterReceipt)
          _dateField(
            context,
            renewalMode ? 'Renewal start date' : 'Receipt date',
            start,
            (d) => _edit(() {
              start = d;
              if (renewalMode) {
                renew = pledgeRenewal(d);
                due = renew;
              }
            }),
            first: renewalMode ? null : originated,
            last: _today,
          ),
        _pair(
          _dateField(
            context,
            'Interest due',
            due,
            (d) => _edit(() => due = d),
            first: start,
          ),
          _dateField(
            context,
            'Renew by',
            renew,
            (d) => _edit(() => renew = d),
            first: start,
          ),
        ),
        _field('Repayment terms (optional)', (s) => note = s, initial: note),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: Text(
            'Estimates use simple interest on the outstanding principal and a 365-day year.',
            style: K.small,
          ),
        ),
      ],
    );
  }
}

class _LenderField extends StatelessWidget {
  const _LenderField({required this.lender, required this.onTap});
  final String lender;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: PressInk(
      borderRadius: BorderRadius.circular(K.rSm),
      onTap: onTap,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Bank or lender',
          floatingLabelBehavior: FloatingLabelBehavior.always,
          prefixIcon: lender.isEmpty
              ? const Icon(Icons.account_balance_outlined)
              : Padding(
                  padding: const EdgeInsets.all(10),
                  child: ProductBadge.pledge(lender, size: 32),
                ),
          suffixIcon: const Icon(Icons.expand_more_rounded),
        ),
        child: Text(
          lender.isEmpty ? 'Choose bank or lender' : lender,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: K.body.copyWith(color: lender.isEmpty ? K.muted : K.text),
        ),
      ),
    ),
  );
}
