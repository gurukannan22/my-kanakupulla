import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'adaptive_pair.dart';
import 'control_animation.dart';

import '../../domain/bank_details.dart';
import '../../domain/finance_providers.dart';
import '../theme.dart';
import 'suggest_provider_sheet.dart';
import 'bank_logo.dart' show bankSlug;
import 'account_identity.dart';
import 'picker_bottom_bar.dart';
import 'sheet_select_field.dart';
import 'press_scale.dart';
import 'section_title.dart';

part 'bank_picker.dart';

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

  BankDetails build({bool includeType = true}) => BankDetails(
    bankName: _clean(bankName),
    accountType: includeType ? accountType : null,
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
    this.bankOnly = false,
    this.detailsOnly = false,
    this.label,
    this.product = 'bank',
  });
  final BankDetailsDraft draft;
  final VoidCallback onChanged;
  final bool bankOnly;

  /// Leaves the bank out, where the form asks for it further up.
  final bool detailsOnly;

  /// Names the bank field.
  final String? label;
  final String product;

  /// Called with the bank's name after it is picked from the list.
  final ValueChanged<String>? onBankPicked;

  @override
  State<BankFields> createState() => _BankFieldsState();
}

class _BankFieldsState extends State<BankFields> {
  BankDetailsDraft get draft => widget.draft;

  bool detailsRequested = false;

  bool get showDetails =>
      detailsRequested ||
      [
        draft.holderName,
        draft.accountNumber,
        draft.ifsc,
        draft.branch,
        draft.upiId,
        draft.customerId,
        draft.crn,
      ].any((value) => value.isNotEmpty);

  Future<void> _pickBank() async {
    final picked = await showBankPicker(
      context,
      selected: draft.bankName,
      product: widget.product,
    );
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
    final gold = widget.product == 'digital-gold';
    final loan = widget.product == 'loan';
    final bankLabel = draft.customBank
        ? (gold ? 'Other platform' : (loan ? 'Other lender' : 'Other bank'))
        : draft.bankName.isEmpty
        ? (gold
              ? 'Choose the platform'
              : loan
              ? 'Choose the lender'
              : 'Choose your bank')
        : draft.bankName;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!widget.bankOnly) ...[
          const SectionTitle(
            'Bank details',
            subtitle:
                'Optional. Kept with this account so you can share them when '
                'someone asks.',
          ),
          const SizedBox(height: 12),
        ],
        if (!widget.detailsOnly)
          Semantics(
            button: true,
            label:
                '${gold
                    ? 'Platform'
                    : loan
                    ? 'Lender'
                    : 'Bank'}, $bankLabel',
            excludeSemantics: true,
            child: PressInk(
              key: const ValueKey('bank-picker'),
              onTap: _pickBank,
              borderRadius: BorderRadius.circular(K.rMd),
              child: InputDecorator(
                decoration: InputDecoration(
                  labelText: widget.label != null
                      ? widget.label!
                      : gold
                      ? 'Platform'
                      : loan
                      ? 'Lender'
                      : widget.bankOnly
                      ? 'Provider bank'
                      : 'Bank',
                  prefixIcon: draft.bankName.trim().isEmpty
                      ? Icon(
                          gold
                              ? Icons.diamond_outlined
                              : Icons.account_balance_outlined,
                        )
                      : Padding(
                          padding: const EdgeInsets.all(10),
                          child: ProductBadge.forType(
                            widget.product,
                            bank: draft.bankName.trim(),
                          ),
                        ),
                  suffixIcon: const Icon(Icons.expand_more),
                ),
                child: Text(
                  bankLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    color: draft.bankName.isEmpty && !draft.customBank
                        ? K.muted
                        : K.text,
                  ),
                ),
              ),
            ),
          ),
        if (draft.customBank && !widget.detailsOnly)
          _field(
            key: const ValueKey('custom-bank-name'),
            label: gold
                ? 'Platform name'
                : loan
                ? 'Lender name'
                : 'Bank name',
            initial: draft.bankName,
            caps: TextCapitalization.words,
            onChanged: (v) {
              draft.bankName = v;
              widget.onChanged();
            },
            validator: (v) => draft.customBank && (v ?? '').trim().isEmpty
                ? (gold
                      ? 'Type the platform name'
                      : loan
                      ? 'Type the lender name'
                      : 'Type the bank name')
                : null,
          ),
        if (draft.customBank && !widget.detailsOnly)
          SuggestProviderButton(
            kind: gold
                ? ProviderKind.digitalGold
                : loan || widget.product == 'gold'
                ? ProviderKind.lender
                : ProviderKind.bank,
            name: () => draft.bankName,
          ),
        if (!widget.bankOnly) ...[
          if (!widget.detailsOnly) const SizedBox(height: K.s3),
          SheetSelectField<String>(
            key: const ValueKey('bank-account-type'),
            value: bankAccountTypes.contains(draft.accountType)
                ? draft.accountType
                : '',
            labelText: 'Bank account type (optional)',
            helperText: switch (draft.accountType) {
              final type? when !bankAccountTypes.contains(type) =>
                'Previously saved as $type',
              _ => null,
            },
            searchable: false,
            options: [
              const SheetSelectOption(value: '', label: 'Not specified'),
              for (final type in bankAccountTypes)
                SheetSelectOption(value: type, label: type),
            ],
            onChanged: (type) {
              setState(() => draft.accountType = type == '' ? null : type);
              widget.onChanged();
            },
          ),
          if (!showDetails)
            TextButton.icon(
              icon: const Icon(Icons.add),
              label: const Text('Add optional bank details'),
              onPressed: () => setState(() => detailsRequested = true),
            )
          else ...[
            _field(
              label: 'Account holder name',
              initial: draft.holderName,
              caps: TextCapitalization.words,
              onChanged: (v) => draft.holderName = v,
            ),
            AdaptivePair(
              top: true,
              primary: _field(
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
              secondary: _field(
                key: const ValueKey('bank-ifsc'),
                label: 'IFSC',
                initial: draft.ifsc,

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
            ),
            AdaptivePair(
              top: true,
              primary: _field(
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
              secondary: _field(
                label: 'Branch',
                initial: draft.branch,
                caps: TextCapitalization.words,
                onChanged: (v) => draft.branch = v,
              ),
            ),
            AdaptivePair(
              top: true,
              primary: _field(
                label: 'Customer ID',
                initial: draft.customerId,
                onChanged: (v) => draft.customerId = v,
              ),
              secondary: _field(
                label: 'CRN',
                initial: draft.crn,

                onChanged: (v) => draft.crn = v,
              ),
            ),
          ],
        ],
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
