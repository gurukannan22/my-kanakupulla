import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import '../../domain/account_credit.dart';
import '../../domain/bank_details.dart';
import '../../domain/money.dart';
import '../theme.dart';
import 'bank_fields.dart' show otherBank, showBankPicker;
import 'account_identity.dart';
import 'amount_field.dart';
import 'billing_day_field.dart';
import 'calendar_date_field.dart';
import 'card_brand.dart';

/// An unsaved form draft; caller commits it only after successful validation.
class CardDetailsDraft {
  CardDetailsDraft([CardDetails? details])
    : limit = _decimal(details?.limitPaise),
      low = _decimal(details?.lowAvailablePaise),
      providerBank = details?.providerBank ?? '',
      customProviderBank = _isCustomBank(details?.providerBank),
      coBrand = details?.coBrand ?? '',
      customCoBrand = _isCustomCoBrand(details?.coBrand),
      network = details?.network,
      lastFour = details?.lastFour ?? '',
      colorValue = details?.colorValue,
      billingDay = details?.billingDay,
      due = details?.paymentDue,
      availableFirst = details?.showAvailableFirst ?? false;

  String limit, low, providerBank, coBrand, lastFour;
  String? network;
  int? billingDay, colorValue;
  DateTime? due;
  bool availableFirst, customProviderBank, customCoBrand;
  bool coBrandEdited = false;

  int _providerSelection = 0;
  int _coBrandSelection = 0;

  static bool _isCustomBank(String? name) =>
      name != null &&
      name.trim().isNotEmpty &&
      !indianBanks.values.any((group) => group.contains(name));

  static bool _isCustomCoBrand(String? name) =>
      name != null &&
      name.trim().isNotEmpty &&
      !cardCoBrands.any(
        (b) => b.toLowerCase() == name.trim().toLowerCase(),
      );

  static String _decimal(int? value) =>
      value == null ? '' : money(value, showPaise: true).substring(1);

  void maybeInferCoBrand(String cardName) {
    if (coBrandEdited || customCoBrand) return;
    final inferred = inferCardCoBrand(cardName) ?? '';
    if (inferred != coBrand) {
      coBrand = inferred;
      _coBrandSelection++;
    }
  }

  CardDetails build() => CardDetails(
    limitPaise: parseRupees(limit),
    providerBank: providerBank.trim().isEmpty ? null : providerBank.trim(),
    coBrand: coBrand.trim().isEmpty ? null : coBrand.trim(),
    network: network,
    lastFour: normalizeLastFour(lastFour),
    colorValue: colorValue,
    billingDay: billingDay,
    lowAvailablePaise: parseRupees(low, allowZero: true),
    paymentDue: due,
    showAvailableFirst: availableFirst,
  );
}

class CardFields extends StatelessWidget {
  const CardFields({super.key, required this.draft, required this.onChanged});
  final CardDetailsDraft draft;
  final VoidCallback onChanged;

  Future<void> _pickProvider(BuildContext context) async {
    final selected = await showBankPicker(
      context,
      selected: draft.providerBank,
      product: 'card',
    );
    if (selected == null || !context.mounted) return;
    final custom = selected.startsWith(otherBank);
    final name = custom
        ? selected.substring(otherBank.length).trim()
        : selected;
    if (!custom || name.isNotEmpty || !draft.customProviderBank) {
      draft.providerBank = name;
    }
    draft.customProviderBank = custom;
    draft._providerSelection++;
    onChanged();
  }

  void _clearProvider() {
    draft.providerBank = '';
    draft.customProviderBank = false;
    onChanged();
  }

  Future<void> _pickCoBrand(BuildContext context) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _CoBrandPicker(selected: draft.coBrand),
    );
    if (selected == null || !context.mounted) return;
    final custom = selected.startsWith(otherBank);
    final name = custom
        ? selected.substring(otherBank.length).trim()
        : selected;
    if (!custom || name.isNotEmpty || !draft.customCoBrand) {
      draft.coBrand = name;
    }
    draft.customCoBrand = custom;
    draft.coBrandEdited = true;
    draft._coBrandSelection++;
    onChanged();
  }

  void _clearCoBrand() {
    draft.coBrand = '';
    draft.customCoBrand = false;
    draft.coBrandEdited = true;
    draft._coBrandSelection++;
    onChanged();
  }

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text('Credit card details', style: K.h3),
      const SizedBox(height: 8),
      InkWell(
        key: const ValueKey('provider-bank-picker'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _pickProvider(context),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: 'Provider bank',
            prefixIcon: draft.providerBank.trim().isEmpty
                ? const Icon(Icons.account_balance_outlined)
                : Padding(
                    padding: const EdgeInsets.all(10),
                    child: ProductBadge.forType(
                      'card',
                      bank: draft.providerBank.trim(),
                    ),
                  ),
            suffixIcon: draft.providerBank.isEmpty && !draft.customProviderBank
                ? const Icon(Icons.expand_more)
                : IconButton(
                    tooltip: 'Clear provider bank',
                    icon: const Icon(Icons.close),
                    onPressed: _clearProvider,
                  ),
          ),
          child: Text(
            draft.customProviderBank
                ? 'Other bank'
                : draft.providerBank.isEmpty
                ? 'Choose a bank'
                : draft.providerBank,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      if (draft.customProviderBank) ...[
        const SizedBox(height: 12),
        TextFormField(
          key: ValueKey(('custom-provider-bank', draft._providerSelection)),
          initialValue: draft.providerBank,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Bank name'),
          onChanged: (name) => draft.providerBank = name,
        ),
      ],
      const SizedBox(height: 12),
      InkWell(
        key: const ValueKey('card-cobrand-picker'),
        borderRadius: BorderRadius.circular(12),
        onTap: () => _pickCoBrand(context),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: 'Card co-brand (optional)',
            helperText: 'Shows its own logo & colour (e.g. Amazon Pay).',
            prefixIcon: draft.coBrand.trim().isEmpty
                ? const Icon(Icons.credit_card_rounded)
                : Padding(
                    padding: const EdgeInsets.all(10),
                    child: CoBrandLogo(draft.coBrand.trim(), size: 28),
                  ),
            suffixIcon: draft.coBrand.isEmpty && !draft.customCoBrand
                ? const Icon(Icons.expand_more)
                : IconButton(
                    tooltip: 'Clear co-brand',
                    icon: const Icon(Icons.close),
                    onPressed: _clearCoBrand,
                  ),
          ),
          child: Text(
            draft.customCoBrand
                ? 'Other co-brand'
                : draft.coBrand.isEmpty
                ? 'Use bank logo'
                : draft.coBrand,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
      if (draft.customCoBrand) ...[
        const SizedBox(height: 12),
        TextFormField(
          key: ValueKey(('custom-cobrand', draft._coBrandSelection)),
          initialValue: draft.coBrand,
          textCapitalization: TextCapitalization.words,
          decoration: const InputDecoration(labelText: 'Co-brand name'),
          onChanged: (name) {
            draft.coBrand = name;
            draft.coBrandEdited = true;
          },
        ),
      ],
      const SizedBox(height: 12),
      Text('Card network (optional)', style: K.label),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 6,
        children: [
          for (final net in cardNetworks)
            ChoiceChip(
              label: Text(net),
              selected: draft.network == net,
              onSelected: (selected) {
                draft.network = selected ? net : null;
                onChanged();
              },
            ),
        ],
      ),
      const SizedBox(height: 12),
      TextFormField(
        key: const ValueKey('card-last-four'),
        initialValue: draft.lastFour,
        keyboardType: TextInputType.number,
        textInputAction: TextInputAction.done,
        inputFormatters: [
          FilteringTextInputFormatter.digitsOnly,
          LengthLimitingTextInputFormatter(4),
        ],
        decoration: const InputDecoration(
          labelText: 'Last 4 digits (optional)',
          hintText: 'e.g. 4821',
        ),
        onChanged: (value) {
          draft.lastFour = value;
          onChanged();
        },
        validator: (value) {
          final v = value?.trim() ?? '';
          if (v.isEmpty) return null;
          return v.length == 4 ? null : 'Enter 4 digits';
        },
      ),
      const SizedBox(height: 12),
      Text('Card colour', style: K.label),
      const SizedBox(height: 6),
      Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          ChoiceChip(
            key: const ValueKey('card-color-auto'),
            label: const Text('Auto'),
            selected: draft.colorValue == null,
            onSelected: (_) {
              draft.colorValue = null;
              onChanged();
            },
          ),
          for (final (swatch, label) in cardSwatchColors)
            Semantics(
              label: '$label card colour',
              selected: draft.colorValue == swatch.toARGB32(),
              button: true,
              child: InkWell(
                key: ValueKey('card-color-${swatch.toARGB32()}'),
                borderRadius: BorderRadius.circular(18),
                onTap: () {
                  draft.colorValue =
                      draft.colorValue == swatch.toARGB32()
                      ? null
                      : swatch.toARGB32();
                  onChanged();
                },
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: BoxDecoration(
                    color: swatch,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: draft.colorValue == swatch.toARGB32()
                          ? K.text
                          : K.border,
                      width: draft.colorValue == swatch.toARGB32() ? 2.5 : 1,
                    ),
                  ),
                  child: draft.colorValue == swatch.toARGB32()
                      ? const Icon(Icons.check, size: 16, color: Colors.white)
                      : null,
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      BillingDayField(
        value: draft.billingDay,
        onSelected: (value) {
          draft.billingDay = value;
          onChanged();
        },
      ),
      const SizedBox(height: 12),
      AmountField(
        key: const ValueKey('credit-limit'),
        labelText: 'Credit limit (optional)',
        initialValue: draft.limit,
        onChanged: (value) {
          draft.limit = value;
          onChanged();
        },
        validator: (value) =>
            value != null &&
                value.trim().isNotEmpty &&
                parseRupees(value) == null
            ? 'Enter a positive credit limit in INR'
            : null,
      ),
      const SizedBox(height: 12),
      AmountField(
        key: const ValueKey('low-available-credit'),
        labelText: 'Low available credit (optional)',
        initialValue: draft.low,
        helperText: 'Shows a warning in Account Detail.',
        onChanged: (value) {
          draft.low = value;
          onChanged();
        },
        validator: (value) {
          if (value == null || value.trim().isEmpty) return null;
          final low = parseRupees(value, allowZero: true);
          final limit = parseRupees(draft.limit);
          if (low == null) return 'Enter a valid INR amount';
          if (limit == null) return 'Enter a credit limit first';
          return low > limit
              ? 'Threshold cannot exceed the credit limit'
              : null;
        },
      ),
      const SizedBox(height: 12),
      DropdownButtonFormField<bool>(
        initialValue: draft.availableFirst,
        isExpanded: true,
        decoration: const InputDecoration(
          labelText: 'Show first in Account Detail',
        ),
        items: const [
          DropdownMenuItem(value: false, child: Text('Amount owed')),
          DropdownMenuItem(value: true, child: Text('Available credit')),
        ],
        onChanged: (value) {
          if (value != null) draft.availableFirst = value;
        },
        validator: (value) => value == true && parseRupees(draft.limit) == null
            ? 'Enter a limit to show available credit first'
            : null,
      ),
      const SizedBox(height: 8),
      CalendarDateField(
        label: 'Next payment due',
        value: draft.due,
        onSelected: (value) {
          draft.due = value;
          onChanged();
        },
        onClear: () {
          draft.due = null;
          onChanged();
        },
        clearTooltip: 'Clear payment due date',
      ),
    ],
  );
}

class _CoBrandPicker extends StatefulWidget {
  const _CoBrandPicker({this.selected});
  final String? selected;

  @override
  State<_CoBrandPicker> createState() => _CoBrandPickerState();
}

class _CoBrandPickerState extends State<_CoBrandPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final query = _query.trim();
    final lower = query.toLowerCase();
    final selected = widget.selected?.trim().toLowerCase() ?? '';
    final matches = [
      for (final brand in knownCoBrands)
        if (brand.toLowerCase().contains(lower)) brand,
    ];
    return SizedBox(
      height: MediaQuery.sizeOf(context).height * 0.7,
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              decoration: const InputDecoration(
                hintText: 'Search co-brands',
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
                ListTile(
                  leading: const Icon(Icons.block),
                  title: const Text('No co-brand'),
                  trailing: selected.isEmpty
                      ? Icon(Icons.check, color: K.positive)
                      : null,
                  onTap: () => Navigator.pop(context, ''),
                ),
                for (final brand in matches)
                  ListTile(
                    leading: CoBrandLogo(brand, size: 36),
                    title: Text(brand),
                    trailing: brand.toLowerCase() == selected
                        ? Icon(Icons.check, color: K.positive)
                        : null,
                    onTap: () => Navigator.pop(context, brand),
                  ),
                const Divider(height: 24),
                ListTile(
                  leading: const Icon(Icons.edit_outlined),
                  title: const Text('Other co-brand'),
                  subtitle: Text(
                    query.isEmpty
                        ? 'Type the co-brand name'
                        : 'Use "$query"',
                  ),
                  onTap: () => Navigator.pop(context, '$otherBank$query'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
