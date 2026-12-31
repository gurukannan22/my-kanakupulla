import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/segmented.dart';
import '../../common/adaptive_pair.dart';
import '../../common/calendar_date_field.dart';
import '../../common/amount_field.dart';
import '../debts/debt_actions.dart';
import '../../../domain/money.dart';
import '../explore/app_features.dart';
import '../../common/page_tint.dart';
import '../../../domain/debt.dart';
import '../../../domain/ledger.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/app_services.dart';
import '../../common/contact_picker.dart';
import '../../common/deposit_fields.dart'
    show depositRateText, parseDepositRate;
import '../../common/name_suggestions.dart';
import '../../common/form_page.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';
import 'amount_calculator_dialog.dart';

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

/// The "I Lent" / "I Borrowed" form.
class DebtFormPage extends ConsumerStatefulWidget implements TintedPage {
  const DebtFormPage({super.key, required this.kind, this.record})
    : existing = null;
  DebtFormPage.edit(Debt this.existing, {super.key})
    : kind = existing.kind,
      record = null;
  final DebtKind kind;
  final LedgerTransaction? record;
  final Debt? existing;

  @override
  Color pageTint(BuildContext context) => AppFeature.debts.color;

  @override
  ConsumerState<DebtFormPage> createState() => _DebtFormPageState();
}

class _DebtFormPageState extends ConsumerState<DebtFormPage> {
  late final _old = widget.existing;
  late final _name = TextEditingController(text: _old?.person);
  late final _note = TextEditingController(
    text: _old?.note ?? widget.record?.title,
  );
  late String? _accountId = _old?.accountId;
  late int _amountPaise = _old?.amountPaise ?? widget.record?.amountPaise ?? 0;
  late DateTime _date = _old?.date ?? widget.record?.date ?? _today();
  late DateTime? _due = _old?.dueDate;
  bool _accountResolved = false;

  late bool _withInterest = _old?.interest != null;
  late InterestPer _per = _old?.interest?.per ?? InterestPer.month;
  late final _startRate = switch (_old?.interest) {
    final terms? => depositRateText(terms.rateBps),
    null => '',
  };
  late final _rate = TextEditingController(text: _startRate);

  /// Null without interest, or while the rate is not valid.
  DebtInterest? get _interest => switch (parseDepositRate(_rate.text)) {
    final rate? when _withInterest && rate > 0 => DebtInterest(rate, _per),
    _ => null,
  };

  final _form = GlobalKey<FormState>();
  late DebtKind _kind = widget.kind;
  late final _amount = TextEditingController(
    text: _amountPaise > 0 ? rupeeInput(_amountPaise) : '',
  );

  final _nameFocus = FocusNode();

  bool get _lent => _kind == DebtKind.lent;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_accountResolved) return;
    _accountResolved = true;
    final record = widget.record;
    if (record == null) return;
    final ids = ref
        .read(bookControllerProvider)
        .activeAccounts
        .map((a) => a.id)
        .toSet();
    _accountId = record.postings
        .map((p) => p.accountId)
        .where(ids.contains)
        .firstOrNull;
  }

  bool get _hasEdits =>
      _name.text.trim() != (_old?.person ?? '') ||
      _note.text != (_old?.note ?? widget.record?.title ?? '') ||
      _amountPaise != (_old?.amountPaise ?? widget.record?.amountPaise ?? 0) ||
      _due != _old?.dueDate ||
      _withInterest != (_old?.interest != null) ||
      (_withInterest &&
          (_rate.text != _startRate ||
              _per != (_old?.interest?.per ?? InterestPer.month))) ||
      (_old != null && (_date != _old.date || _accountId != _old.accountId));

  @override
  void dispose() {
    _name.dispose();
    _nameFocus.dispose();
    _amount.dispose();
    _rate.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickContact() async {
    final name = await pickContactName(
      context,
      ref.read(deviceServicesProvider),
    );
    if (name != null && mounted) {
      setState(() => _name.text = name);
    }
  }

  Future<void> _editAmount() async {
    final value = await showAmountCalculator(context, _amountPaise);
    if (value != null && mounted) {
      setState(() {
        _amountPaise = value;
        _amount.text = value > 0 ? rupeeInput(value) : '';
      });
    }
  }

  void _setDate(DateTime day) => setState(() {
    _date = day;
    if (_due?.isBefore(day) ?? false) _due = day;
  });

  void _setKind(DebtKind kind) => setState(() {
    _kind = kind;
    // A card can lend money but cannot receive it.
    final payable = ref
        .read(bookControllerProvider)
        .paymentAccountsFor(
          ref.read(bookControllerProvider).workspace,
          paying: _lent,
        );
    if (widget.record == null && !payable.any((a) => a.id == _accountId)) {
      _accountId = null;
    }
  });

  /// What the rate comes to, in rupees once there is an amount.
  String get _interestNote {
    const order = 'Repayments cover interest first, then the amount.';
    final terms = _interest;
    if (terms == null || _amountPaise <= 0) return order;
    final paise = (_amountPaise * terms.rateBps / 10000).round();
    return 'About ${money(paise)} ${terms.per.label} on '
        '${money(_amountPaise)}. $order';
  }

  void _save() {
    final name = _name.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    if (name.isEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _lent ? 'Enter who you lent to.' : 'Enter who you borrowed from.',
          ),
        ),
      );
      return;
    }
    if (_amountPaise <= 0) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Enter an amount greater than zero.')),
      );
      return;
    }
    if (_withInterest && _interest == null) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Enter an interest rate above 0, up to 100%.'),
        ),
      );
      return;
    }
    final app = ref.read(bookControllerProvider);
    final record = widget.record;
    if (_old case final old?) {
      if (_amountPaise < old.repaidPaise) {
        messenger.showSnackBar(
          SnackBar(
            content: Text(
              app.showBalance
                  ? '${money(old.repaidPaise)} is already repaid, so the amount cannot be lower.'
                  : 'The amount cannot be lower than what is already repaid.',
            ),
          ),
        );
        return;
      }
      if (!app.editDebt(
        old,
        person: name,
        amountPaise: _amountPaise,
        date: _date,
        dueDate: _due,
        note: _note.text.trim(),
        accountId: _accountId,
        interest: _interest,
      )) {
        messenger.showSnackBar(
          const SnackBar(
            content: Text('This debt changed. Open it again to edit it.'),
          ),
        );
        return;
      }
      Navigator.of(context).pop();
      return;
    }
    final debt = Debt(
      id: record == null
          ? 'debt-${DateTime.now().microsecondsSinceEpoch}'
          : 'rec-${record.id}',
      workspaceId: app.workspace,
      kind: _kind,
      person: name,
      amountPaise: _amountPaise,
      date: _date,
      dueDate: _due,
      note: _note.text.trim(),
      accountId: _accountId,
      interest: _interest,
    );
    if (record == null) {
      app.addDebt(debt, postToAccount: _accountId != null);
    } else if (!app.addDebtFromRecord(debt, record)) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            app.hasDebtForRecord(record)
                ? 'This record is already linked to a debt.'
                : 'This record is no longer available in this workspace.',
          ),
        ),
      );
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    // A linked record already moved the money, so its own account is shown.
    final old = _old;
    final linked =
        widget.record != null || (old?.id.startsWith('rec-') ?? false);
    final payable = linked
        ? app.activeAccounts
        : app.paymentAccountsFor(app.workspace, paying: _lent).toList();
    final accounts = [
      ...payable,
      // An archived or changed account stays selectable for its own debt.
      if (old != null && !payable.any((a) => a.id == old.accountId))
        ...app.accounts.where((a) => a.id == old.accountId),
    ];
    final posted = old == null ? null : app.postedDebtRecord(old);
    final note = old != null
        ? linked
              ? 'This debt was made from a record. That record and account balances stay as they are.'
              : posted != null && _accountId == null
              ? 'The record added with this debt will be deleted, and its account balance goes back.'
              : posted != null
              ? 'The record added with this debt changes too.'
              : _accountId != null && _accountId != old.accountId
              ? _lent
                    ? 'The amount will be taken out of this account.'
                    : 'The amount will be added to this account.'
              : 'Only the debt changes. Account balances stay as they are.'
        : widget.record != null
        ? 'Linked to the record "${widget.record!.title}". Account balances stay as they are.'
        : _accountId == null
        ? 'Only the debt is saved. No account balance changes.'
        : _lent
        ? 'The amount will be taken out of this account.'
        : 'The amount will be added to this account.';
    return FormPage(
      formKey: _form,
      title: old != null ? 'Edit debt' : 'New debt',
      subtitle: null,
      saveLabel: 'Save',
      onSave: _save,
      hasEdits: _hasEdits,
      hero: old != null
          ? Text(old.sentence, style: K.headerNote)
          : Segmented<DebtKind>(
              options: const {
                DebtKind.lent: 'I Lent',
                DebtKind.borrowed: 'I Borrowed',
              },
              value: _kind,
              onChanged: _setKind,
            ),
      onChanged: () => setState(() {}),
      children: [
        TextFormField(
          controller: _name,
          focusNode: _nameFocus,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: _lent
                ? 'To whom you have lent?'
                : 'From whom you have borrowed?',
            suffixIcon: ContactPickerIconButton(onPressed: _pickContact),
          ),
        ),
        PeopleSuggestions(
          controller: _name,
          focusNode: _nameFocus,
          known: [for (final p in app.knownPeople) p.name],
          onPicked: (name) => setState(() => _name.text = name),
        ),
        const SizedBox(height: K.s3),
        TextFormField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Description',
            hintText: 'What was it for?',
          ),
        ),
        const SizedBox(height: K.s3),
        Stack(
          children: [
            AmountField(
              controller: _amount,
              labelText: 'Amount in INR',
              onChanged: (v) => setState(
                () => _amountPaise = parseRupees(v, allowZero: true) ?? 0,
              ),
            ),
            PositionedDirectional(
              end: K.s1,
              top: K.s1,
              child: IconButton(
                tooltip: 'Calculator',
                icon: Icon(Icons.calculate_outlined, color: K.muted),
                onPressed: _editAmount,
              ),
            ),
          ],
        ),
        const SizedBox(height: K.s3),
        SheetSelectField<String?>(
          key: ValueKey(_kind),
          value: _accountId,
          labelText: 'Account',
          hintText: 'No account',
          options: [
            if (_accountId != null)
              const SheetSelectOption<String?>(
                value: null,
                label: 'No account',
              ),
            for (final a in accounts)
              SheetSelectOption<String?>(
                value: a.id,
                label: a.name,
                searchText: a.bankDetails?.bankName ?? a.cardDetails?.coBrand,
                child: AccountLabel(a),
              ),
          ],
          onChanged: (v) => setState(() => _accountId = v),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(K.s5, K.s2, K.s5, K.s3),
          child: Text(note, style: K.small),
        ),
        AdaptivePair(
          top: true,
          primary: CalendarDateField(
            label: 'Date',
            value: _date,
            onSelected: _setDate,
          ),
          secondary: CalendarDateField(
            label: 'Due date',
            value: _due,
            initialDate: _date,
            onSelected: (day) =>
                setState(() => _due = day.isBefore(_date) ? _date : day),
            onClear: () => setState(() => _due = null),
            clearTooltip: 'Remove due date',
          ),
        ),
        // Together keeps no interest records of its own.
        if (app.workspace == 'me') ...[
          const SizedBox(height: K.s2),
          SwitchListTile(
            title: const Text('With interest'),
            value: _withInterest,
            onChanged: (on) => setState(() => _withInterest = on),
          ),
          if (_withInterest) ...[
            const SizedBox(height: K.s2),
            TextFormField(
              controller: _rate,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Interest rate',
                suffixText: '%',
              ),
            ),
            const SizedBox(height: K.s3),
            Segmented<InterestPer>(
              options: const {
                InterestPer.month: 'Per month',
                InterestPer.year: 'Per year',
              },
              value: _per,
              onChanged: (per) => setState(() => _per = per),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(K.s5, K.s2, K.s5, 0),
              child: Text(_interestNote, style: K.small),
            ),
          ],
        ],
      ],
    );
  }
}
