import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/debt.dart';
import '../../../domain/ledger.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/app_services.dart';
import '../../common/full_date.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';
import 'amount_calculator_dialog.dart';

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
  const DebtFormPage({super.key, required this.kind, this.record});
  final DebtKind kind;
  final LedgerTransaction? record;

  @override
  ConsumerState<DebtFormPage> createState() => _DebtFormPageState();
}

class _DebtFormPageState extends ConsumerState<DebtFormPage> {
  final _name = TextEditingController();
  late final _note = TextEditingController(text: widget.record?.title ?? '');
  String? _accountId;
  late int _amountPaise = widget.record?.amountPaise ?? 0;
  late DateTime _date = widget.record?.date ?? _today();
  late DateTime _due = DateTime(_date.year + 1, _date.month, _date.day);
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

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickContact() async {
    final picked = await ref.read(deviceServicesProvider)?.pickContact();
    if (picked == null) return;
    if (!mounted) return;
    if (picked.name != null) {
      setState(() => _name.text = picked.name!);
    } else if (picked.denied) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Contacts access is off. Type the name instead.'),
        ),
      );
    }
  }

  Future<void> _editAmount() async {
    final value = await showAmountCalculator(context, _amountPaise);
    if (value != null && mounted) setState(() => _amountPaise = value);
  }

  Future<void> _pickDate({required bool due}) async {
    final current = due ? _due : _date;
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
        if (_due.isBefore(picked)) _due = picked;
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
    final accounts = app.activeAccounts;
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
    return Scaffold(
      backgroundColor: K.canvas,
      appBar: AppBar(
        backgroundColor: K.appBar,
        foregroundColor: K.text,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(_lent ? 'I Lent' : 'I Borrowed'),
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
                suffix: IconButton(
                  tooltip: 'Choose from contacts',
                  icon: Icon(Icons.contacts_outlined, color: K.muted),
                  onPressed: _pickContact,
                ),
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
              hintText: 'Select an account, please.',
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
                    searchText: a.bankDetails?.bankName ?? a.cardDetails?.coBrand,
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
            child: Text(fullDate(_due), style: valueStyle),
          ),
          if (widget.record != null) ...[
            const SizedBox(height: 16),
            Text(
              'Linked to the record "${widget.record!.title}". Account balances stay as they are.',
              style: K.small,
            ),
          ] else if (_accountId != null) ...[
            const SizedBox(height: 16),
            Text(
              _lent
                  ? 'The amount will be taken out of this account.'
                  : 'The amount will be added to this account.',
              style: K.small,
            ),
          ],
        ],
      ),
    );
  }
}
