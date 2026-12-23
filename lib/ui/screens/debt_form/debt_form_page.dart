import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/debt.dart';
import '../../../domain/ledger.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/app_services.dart';
import '../../common/contact_picker.dart';
import '../../common/form_page.dart';
import '../../common/full_date.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';
import 'amount_calculator_dialog.dart';
import '../../common/press_scale.dart';

part 'field_row.dart';

String _plainAmount(int paise) {
  final fraction = paise.abs() % 100;
  final whole = paise ~/ 100;
  return fraction == 0
      ? '$whole'
      : '$whole.${fraction.toString().padLeft(2, '0')}';
}

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

/// The "I Lent" / "I Borrowed" form.
class DebtFormPage extends ConsumerStatefulWidget {
  const DebtFormPage({super.key, required this.kind, this.record})
    : existing = null;
  DebtFormPage.edit(Debt this.existing, {super.key})
    : kind = existing.kind,
      record = null;
  final DebtKind kind;
  final LedgerTransaction? record;
  final Debt? existing;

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

  bool get _lent => widget.kind == DebtKind.lent;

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
      (_old != null && (_date != _old.date || _accountId != _old.accountId));

  Future<void> _close() async {
    if (_hasEdits && !await confirmDiscard(context)) return;
    if (mounted) Navigator.of(context).pop();
  }

  @override
  void dispose() {
    _name.dispose();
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
    if (value != null && mounted) setState(() => _amountPaise = value);
  }

  Future<void> _pickDate({required bool due}) async {
    final current = due ? _due ?? _date : _date;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: due ? _date : DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (due) {
        _due = picked;
      } else {
        _date = picked;
        if (_due?.isBefore(picked) ?? false) _due = picked;
      }
    });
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
      kind: widget.kind,
      person: name,
      amountPaise: _amountPaise,
      date: _date,
      dueDate: _due,
      note: _note.text.trim(),
      accountId: _accountId,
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
    final valueStyle = K.body.copyWith(fontSize: 17, color: K.text);
    final hintStyle = valueStyle.copyWith(color: K.faint);
    InputDecoration plain(String hint, {Widget? suffix}) => InputDecoration(
      hintText: hint,
      hintStyle: hintStyle,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      filled: false,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 6),
      suffixIcon: suffix,
    );
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _close();
      },
      child: Scaffold(
        backgroundColor: K.canvas,
        appBar: AppBar(
          backgroundColor: K.appBar,
          foregroundColor: K.text,
          surfaceTintColor: Colors.transparent,
          leading: IconButton(
            tooltip: 'Close',
            icon: const Icon(Icons.close),
            onPressed: _close,
          ),
          title: Text(
            old != null
                ? 'Edit debt'
                : _lent
                ? 'I Lent'
                : 'I Borrowed',
          ),
          actions: [
            IconButton(
              tooltip: 'Save',
              icon: const Icon(Icons.check),
              onPressed: _save,
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            _FieldRow(
              label: 'Name',
              child: TextField(
                controller: _name,
                style: valueStyle,
                cursorColor: K.button,
                textCapitalization: TextCapitalization.words,
                decoration: plain(
                  _lent
                      ? 'To whom you have lent?'
                      : 'From whom you have borrowed?',
                  suffix: ContactPickerIconButton(onPressed: _pickContact),
                ),
              ),
            ),
            _FieldRow(
              label: 'Description',
              child: TextField(
                controller: _note,
                style: valueStyle,
                cursorColor: K.button,
                textCapitalization: TextCapitalization.sentences,
                decoration: plain('What was it for?'),
              ),
            ),
            _FieldRow(
              label: 'Account',
              child: SheetSelectField<String?>(
                value: _accountId,
                sheetTitle: 'Account',
                plain: true,
                plainStyle: valueStyle,
                plainHintStyle: hintStyle,
                hintText: 'No account',
                options: [
                  if (_accountId != null)
                    SheetSelectOption<String?>(
                      value: null,
                      label: 'No account',
                      child: Text('No account', style: valueStyle),
                    ),
                  for (final a in accounts)
                    SheetSelectOption<String?>(
                      value: a.id,
                      label: a.name,
                      searchText:
                          a.bankDetails?.bankName ?? a.cardDetails?.coBrand,
                      child: AccountLabel(a),
                    ),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            ),
            _FieldRow(
              label: 'Amount in INR',
              onTap: _editAmount,
              child: Text(_plainAmount(_amountPaise), style: valueStyle),
            ),
            _FieldRow(
              label: 'Date',
              onTap: () => _pickDate(due: false),
              child: Text(fullDate(_date), style: valueStyle),
            ),
            _FieldRow(
              label: 'Due date',
              onTap: () => _pickDate(due: true),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      _due == null ? 'No due date' : fullDate(_due!),
                      style: _due == null ? hintStyle : valueStyle,
                    ),
                  ),
                  if (_due != null)
                    IconButton(
                      tooltip: 'Remove due date',
                      visualDensity: VisualDensity.compact,
                      icon: Icon(Icons.close_rounded, color: K.muted),
                      onPressed: () => setState(() => _due = null),
                    ),
                ],
              ),
            ),
            if (old != null) ...[
              const SizedBox(height: 16),
              Text(
                linked
                    ? 'This debt was made from a record. That record and account balances stay as they are.'
                    : posted != null && _accountId == null
                    ? 'The record added with this debt will be deleted, and its account balance goes back.'
                    : posted != null
                    ? 'The record added with this debt changes too.'
                    : _accountId != null && _accountId != old.accountId
                    ? _lent
                          ? 'The amount will be taken out of this account.'
                          : 'The amount will be added to this account.'
                    : 'Only the debt changes. Account balances stay as they are.',
                style: K.small,
              ),
            ] else if (widget.record != null) ...[
              const SizedBox(height: 16),
              Text(
                'Linked to the record "${widget.record!.title}". Account balances stay as they are.',
                style: K.small,
              ),
            ] else ...[
              const SizedBox(height: 16),
              Text(
                _accountId == null
                    ? 'Only the debt is saved. No account balance changes.'
                    : _lent
                    ? 'The amount will be taken out of this account.'
                    : 'The amount will be added to this account.',
                style: K.small,
              ),
            ],
          ],
        ),
      ),
    );
  }
}
