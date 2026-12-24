import 'package:flutter/services.dart';
import 'package:flutter/material.dart';

import 'card_catalogue_picker.dart';
import 'adaptive_pair.dart';
import 'control_animation.dart';

import '../../domain/finance_providers.dart' show ProviderKind;
import '../../domain/account_credit.dart';
import '../../domain/bank_details.dart';
import '../../domain/card_catalogue.dart';
import '../../domain/money.dart';
import '../theme.dart';
import 'bank_fields.dart' show otherBank, showBankPicker;
import 'suggest_provider_sheet.dart';
import 'account_identity.dart';
import 'amount_field.dart';
import 'billing_day_field.dart';
import 'calendar_date_field.dart';
import 'card_brand.dart';
import 'picker_bottom_bar.dart';
import 'sheet_select_field.dart';
import 'press_scale.dart';
import 'section_title.dart';
import 'row_inset.dart';
import 'pop_in.dart';

/// An unsaved form draft; caller commits it only after successful validation.
class CardDetailsDraft {
  CardDetailsDraft([CardDetails? details])
    : limit = _decimal(details?.limitPaise),
      low = _decimal(details?.lowAvailablePaise),
      providerBank = details?.providerBank ?? '',
      customProviderBank = _isCustomBank(details?.providerBank),
      coBrand = details?.coBrand ?? '',
      customCoBrand = _isCustomCoBrand(details?.coBrand),
      catalogueCard = details?.catalogueCard,
      network = details?.network,
      lastFour = details?.lastFour ?? '',
      colorValue = details?.colorValue,
      billingDay = details?.billingDay,
      due = details?.paymentDue,
      availableFirst = details?.showAvailableFirst ?? false;

  String limit, low, providerBank, coBrand, lastFour;
  String? network, catalogueCard;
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
      !cardCoBrands.any((b) => b.toLowerCase() == name.trim().toLowerCase());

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

  /// Takes the bank, catalogue link, and co-brand from a card chosen in the card list.
  void applyCatalogueCard(CatalogueCard card) {
    providerBank = card.bank;
    customProviderBank = false;
    catalogueCard = card.name;
    _providerSelection++;
    maybeInferCoBrand(card.name);
  }

  CardDetails build() => CardDetails(
    limitPaise: parseRupees(limit),
    providerBank: providerBank.trim().isEmpty ? null : providerBank.trim(),
    coBrand: coBrand.trim().isEmpty ? null : coBrand.trim(),
    catalogueCard: catalogueCard,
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
      if (draft.providerBank != name) draft.catalogueCard = null;
      draft.providerBank = name;
    }
    draft.customProviderBank = custom;
    draft._providerSelection++;
    onChanged();
  }

  void _clearProvider() {
    draft.providerBank = '';
    draft.customProviderBank = false;
    draft.catalogueCard = null;
    onChanged();
  }

  Future<void> _pickCoBrand(BuildContext context) async {
    final selected = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: sheetStyleOf(context),
      isScrollControlled: true,
      useSafeArea: true,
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
      const SectionTitle('Credit card details'),
      const SizedBox(height: K.s1),
      PressInk(
        key: const ValueKey('provider-bank-picker'),
        borderRadius: BorderRadius.circular(K.rMd),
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
            style: Theme.of(context).textTheme.bodyLarge,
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
        SuggestProviderButton(
          kind: ProviderKind.bank,
          name: () => draft.providerBank,
        ),
      ],
      const SizedBox(height: 12),
      PressInk(
        key: const ValueKey('card-cobrand-picker'),
        borderRadius: BorderRadius.circular(K.rMd),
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
            style: Theme.of(context).textTheme.bodyLarge,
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
      AdaptivePair(
        top: true,
        primary: SheetSelectField<String>(
          key: const ValueKey('card-network'),
          value: draft.network ?? '',
          labelText: 'Card network',
          searchable: false,
          options: [
            const SheetSelectOption(value: '', label: 'Not set'),
            for (final net in cardNetworks)
              SheetSelectOption(
                value: net,
                label: net,
                leading: ExcludeSemantics(
                  child: SizedBox(
                    width: 26,
                    child: PaymentNetworkLogo(
                      net,
                      height: 14,
                      placeholder: Icon(
                        Icons.credit_card_rounded,
                        size: 16,
                        color: K.muted,
                      ),
                    ),
                  ),
                ),
              ),
          ],
          onChanged: (value) {
            draft.network = value == null || value.isEmpty ? null : value;
            onChanged();
          },
        ),
        secondary: TextFormField(
          key: const ValueKey('card-last-four'),
          initialValue: draft.lastFour,
          keyboardType: TextInputType.number,
          textInputAction: TextInputAction.done,
          inputFormatters: [
            FilteringTextInputFormatter.digitsOnly,
            LengthLimitingTextInputFormatter(4),
          ],
          decoration: const InputDecoration(labelText: 'Last 4 digits'),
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
      ),
      const SizedBox(height: 12),
      Padding(
        padding: EdgeInsets.symmetric(horizontal: RowInset.of(context)),
        child: Text('Card colour', style: K.label),
      ),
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
              child: PressInk(
                key: ValueKey('card-color-${swatch.toARGB32()}'),
                borderRadius: BorderRadius.circular(K.rLg),
                onTap: () {
                  draft.colorValue = draft.colorValue == swatch.toARGB32()
                      ? null
                      : swatch.toARGB32();
                  onChanged();
                },
                child: AnimatedContainer(
                  duration: snapDurationOf(context),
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
                  child: PopIn(
                    shown: draft.colorValue == swatch.toARGB32(),
                    child: const Icon(
                      Icons.check,
                      size: 16,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 12),
      AdaptivePair(
        top: true,
        primary: AmountField(
          key: const ValueKey('credit-limit'),
          labelText: 'Credit limit',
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
        secondary: AmountField(
          key: const ValueKey('low-available-credit'),
          labelText: 'Warn below',
          initialValue: draft.low,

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
      ),
      const SizedBox(height: 12),
      SheetSelectField<bool>(
        value: draft.availableFirst,
        labelText: 'Show first in Account Detail',
        searchable: false,
        options: const [
          SheetSelectOption(value: false, label: 'Amount owed'),
          SheetSelectOption(value: true, label: 'Available credit'),
        ],
        onChanged: (value) {
          if (value != null) draft.availableFirst = value;
        },
        validator: (value) => value == true && parseRupees(draft.limit) == null
            ? 'Enter a limit to show available credit first'
            : null,
      ),
      const SizedBox(height: 12),
      AdaptivePair(
        top: true,
        primary: BillingDayField(
          value: draft.billingDay,
          onSelected: (value) {
            draft.billingDay = value;
            onChanged();
          },
        ),
        secondary: CalendarDateField(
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
    return PickerSheetScaffold(
      heightFactor: 0.75,
      body: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.only(bottom: K.s3),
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
              query.isEmpty ? 'Type the co-brand name' : 'Use "$query"',
            ),
            onTap: () => Navigator.pop(context, '$otherBank$query'),
          ),
        ],
      ),
      bottomDock: PickerBottomDock(
        searchField: PickerSearchField(
          key: const ValueKey('cobrand-picker-search'),
          hintText: 'Search co-brands',
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
    );
  }
}

/// Opens the card list. Shows the card the typed details match.
class CardListField extends StatelessWidget {
  const CardListField({super.key, required this.card, required this.onPick});
  final CatalogueCard? card;
  final VoidCallback onPick;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: PressInk(
      key: const ValueKey('card-catalogue-picker'),
      borderRadius: BorderRadius.circular(K.rSm),
      onTap: onPick,
      child: InputDecorator(
        decoration: InputDecoration(
          labelText: 'Choose from card list',
          floatingLabelBehavior: FloatingLabelBehavior.always,
          prefixIcon: card?.artworkUrl == null
              ? const Icon(Icons.style_outlined)
              : Padding(
                  padding: const EdgeInsets.all(K.s2),
                  child: CardArtwork(card!, width: 42, radius: 5),
                ),
          suffixIcon: const Icon(Icons.expand_more_rounded),
        ),
        child: Text(
          card?.name ?? 'Not chosen',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: K.body.copyWith(color: card == null ? K.muted : K.text),
        ),
      ),
    ),
  );
}
