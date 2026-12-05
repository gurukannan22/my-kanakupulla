import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/bank_details.dart';
import '../bank_logo.dart';
import '../theme.dart';

final _allBanks = {for (final group in indianBanks.values) ...group};

/// An unsaved form draft; the caller builds it only after validation.
class BankDetailsDraft {
  BankDetailsDraft([BankDetails? details])
    : bankName = details?.bankName ?? '',
      customBank =
          details?.bankName != null && !_allBanks.contains(details!.bankName),
      accountType = details?.accountType,
      holderName = details?.holderName ?? '',
      accountNumber = details?.accountNumber ?? '',
      ifsc = details?.ifsc ?? '',
      branch = details?.branch ?? '',
      upiId = details?.upiId ?? '',
      customerId = details?.customerId ?? '',
      crn = details?.crn ?? '';

  String bankName, holderName, accountNumber, ifsc, branch, upiId;
  String customerId, crn;
  String? accountType;

  /// True when the owner chose "Other bank" and typed the name.
  bool customBank;

  static String? _clean(String value) =>
      value.trim().isEmpty ? null : value.trim();

  BankDetails build() => BankDetails(
    bankName: _clean(bankName),
    accountType: accountType,
    holderName: _clean(holderName),
    accountNumber: _clean(accountNumber.replaceAll(' ', '')),
    ifsc: _clean(ifsc)?.toUpperCase(),
    branch: _clean(branch),
    upiId: _clean(upiId),
    customerId: _clean(customerId),
    crn: _clean(crn),
  );
}

class BankFields extends StatefulWidget {
  const BankFields({
    super.key,
    required this.draft,
    required this.onChanged,
    this.onBankPicked,
  });
  final BankDetailsDraft draft;
  final VoidCallback onChanged;

  /// Called with the bank's name after it is picked from the list.
  final ValueChanged<String>? onBankPicked;

  @override
  State<BankFields> createState() => _BankFieldsState();
}

class _BankFieldsState extends State<BankFields> {
  BankDetailsDraft get draft => widget.draft;

  Future<void> _pickBank() async {
    final picked = await showBankPicker(context, selected: draft.bankName);
    if (picked == null || !mounted) return;
    setState(() {
      if (picked.startsWith(otherBank)) {
        // The search text, if any, becomes the typed bank name.
        final typed = picked.substring(otherBank.length).trim();
        draft.customBank = true;
        if (typed.isNotEmpty) {
          draft.bankName = typed;
        } else if (_allBanks.contains(draft.bankName)) {
          draft.bankName = '';
        }
      } else {
        draft.customBank = false;
        draft.bankName = picked;
        widget.onBankPicked?.call(picked);
      }
    });
    widget.onChanged();
  }

  Widget _field({
    required String label,
    required String initial,
    required ValueChanged<String> onChanged,
    String? helper,
    TextInputType? keyboard,
    TextCapitalization caps = TextCapitalization.none,
    List<TextInputFormatter>? formatters,
    FormFieldValidator<String>? validator,
    Key? key,
  }) => Padding(
    padding: const EdgeInsets.only(top: 12),
    child: TextFormField(
      key: key,
      initialValue: initial,
      keyboardType: keyboard,
      textCapitalization: caps,
      inputFormatters: formatters,
      autocorrect: false,
      decoration: InputDecoration(labelText: label, helperText: helper),
      onChanged: onChanged,
      validator: validator,
    ),
  );

  @override
  Widget build(BuildContext context) {
    final bankLabel = draft.customBank
        ? 'Other bank'
        : draft.bankName.isEmpty
        ? 'Choose your bank'
        : draft.bankName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Bank details', style: K.h3),
        const SizedBox(height: 4),
        Text(
          'Optional. Kept with this account so you can share them when '
          'someone asks.',
          style: K.small.copyWith(color: K.muted),
        ),
        const SizedBox(height: 12),
        Semantics(
          button: true,
          label: 'Bank, $bankLabel',
          excludeSemantics: true,
          child: InkWell(
            key: const ValueKey('bank-picker'),
            onTap: _pickBank,
            borderRadius: BorderRadius.circular(12),
            child: InputDecorator(
              decoration: InputDecoration(
                labelText: 'Bank',
                prefixIcon: draft.bankName.trim().isEmpty
                    ? const Icon(Icons.account_balance_outlined)
                    : Padding(
                        padding: const EdgeInsets.all(10),
                        child: BankLogo(draft.bankName.trim(), size: 28),
                      ),
                suffixIcon: const Icon(Icons.expand_more),
              ),
              child: Text(
                bankLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: K.body.copyWith(
                  color: draft.bankName.isEmpty && !draft.customBank
                      ? K.muted
                      : K.text,
                ),
              ),
            ),
          ),
        ),
        if (draft.customBank)
          _field(
            key: const ValueKey('custom-bank-name'),
            label: 'Bank name',
            initial: draft.bankName,
            caps: TextCapitalization.words,
            onChanged: (v) => draft.bankName = v,
            validator: (v) => draft.customBank && (v ?? '').trim().isEmpty
                ? 'Type the bank name'
                : null,
          ),
        const SizedBox(height: 14),
        Text('Account type', style: K.label),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            for (final type in bankAccountTypes)
              ChoiceChip(
                label: Text(type),
                selected: draft.accountType == type,
                showCheckmark: false,
                onSelected: (on) {
                  setState(() => draft.accountType = on ? type : null);
                  widget.onChanged();
                },
              ),
          ],
        ),
        _field(
          label: 'Account holder name',
          initial: draft.holderName,
          caps: TextCapitalization.words,
          onChanged: (v) => draft.holderName = v,
        ),
        _field(
          key: const ValueKey('bank-account-number'),
          label: 'Account number',
          initial: draft.accountNumber,
          keyboard: TextInputType.number,
          formatters: [FilteringTextInputFormatter.digitsOnly],
          onChanged: (v) => draft.accountNumber = v,
          validator: (v) {
            final n = (v ?? '').trim();
            return n.isNotEmpty && (n.length < 6 || n.length > 18)
                ? 'Account numbers are 6 to 18 digits'
                : null;
          },
        ),
        _field(
          key: const ValueKey('bank-ifsc'),
          label: 'IFSC',
          initial: draft.ifsc,
          helper: '11 characters, like HDFC0001234',
          caps: TextCapitalization.characters,
          formatters: [
            FilteringTextInputFormatter.allow(RegExp('[A-Za-z0-9]')),
            LengthLimitingTextInputFormatter(11),
            _UpperCase(),
          ],
          onChanged: (v) => draft.ifsc = v,
          validator: (v) {
            final code = (v ?? '').trim().toUpperCase();
            return code.isNotEmpty && !ifscPattern.hasMatch(code)
                ? 'Enter a valid IFSC, like HDFC0001234'
                : null;
          },
        ),
        _field(
          label: 'Branch',
          initial: draft.branch,
          caps: TextCapitalization.words,
          onChanged: (v) => draft.branch = v,
        ),
        _field(
          key: const ValueKey('bank-upi'),
          label: 'UPI ID',
          initial: draft.upiId,
          keyboard: TextInputType.emailAddress,
          onChanged: (v) => draft.upiId = v,
          validator: (v) {
            final id = (v ?? '').trim();
            return id.isNotEmpty && !upiPattern.hasMatch(id)
                ? 'Enter a UPI ID like name@okhdfcbank'
                : null;
          },
        ),
        _field(
          label: 'Customer ID',
          initial: draft.customerId,
          onChanged: (v) => draft.customerId = v,
        ),
        _field(
          label: 'CRN',
          initial: draft.crn,
          helper: 'Customer reference number, if your bank uses one',
          onChanged: (v) => draft.crn = v,
        ),
      ],
    );
  }
}

class _UpperCase extends TextInputFormatter {
  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) => newValue.copyWith(text: newValue.text.toUpperCase());
}

/// Starts the value [showBankPicker] returns when the owner wants to type a
/// bank's name; any search text follows it.
const otherBank = '\u0000other';

Future<String?> showBankPicker(BuildContext context, {String? selected}) =>
    showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _BankPicker(selected: selected),
    );

class _BankPicker extends StatefulWidget {
  const _BankPicker({this.selected});
  final String? selected;
  @override
  State<_BankPicker> createState() => _BankPickerState();
}

class _BankPickerState extends State<_BankPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final q = _query.trim().toLowerCase();
    final groups = [
      for (final MapEntry(key: group, value: banks) in indianBanks.entries)
        (group, banks.where((b) => b.toLowerCase().contains(q)).toList()),
    ].where((g) => g.$2.isNotEmpty).toList();
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.85,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              autofocus: false,
              decoration: const InputDecoration(
                hintText: 'Search banks',
                prefixIcon: Icon(Icons.search),
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
          ),
          Expanded(
            child: ListView(
              padding: EdgeInsets.only(
                bottom: MediaQuery.viewInsetsOf(context).bottom + 16,
              ),
              children: [
                for (final (group, banks) in groups) ...[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                    child: Text(
                      group,
                      style: K.small.copyWith(
                        color: K.muted,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  for (final bank in banks)
                    ListTile(
                      leading: BankLogo(bank, size: 36),
                      title: Text(bank),
                      trailing: bank == widget.selected
                          ? Icon(Icons.check, color: K.positive)
                          : null,
                      onTap: () => Navigator.pop(context, bank),
                    ),
                ],
                if (groups.isEmpty)
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No bank matches "${_query.trim()}".',
                      style: K.body.copyWith(color: K.muted),
                    ),
                  ),
                const Divider(height: 24),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Other bank'),
                  subtitle: Text(
                    _query.trim().isEmpty
                        ? 'Type your bank’s name'
                        : 'Use "${_query.trim()}"',
                  ),
                  onTap: () => Navigator.pop(context, '$otherBank$_query'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
