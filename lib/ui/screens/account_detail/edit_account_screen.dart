import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/bank_details.dart';
import '../../../domain/card_catalogue.dart';
import '../../../domain/gold_investment.dart';
import '../../../domain/investment_funding.dart';
import '../../../domain/investment_product.dart';
import '../../common/investment_product_fields.dart';
import '../../../domain/ledger.dart';
import '../../../domain/term_deposit.dart';
import '../../common/account_identity.dart';
import '../../common/account_type_field.dart';
import '../../common/amount_field.dart';
import '../../common/book_scope.dart';
import '../../common/bank_fields.dart';
import '../../common/loan_fields.dart';
import '../../common/card_catalogue_picker.dart';
import '../../common/card_fields.dart';
import '../../common/creation_fields.dart';
import '../../common/deposit_fields.dart';
import '../../common/app_services.dart';
import '../../common/form_page.dart';
import '../../common/gold_investment_fields.dart';

String _formatOpeningRupees(int paise) {
  if (paise == 0) return '';
  final abs = paise.abs();
  final whole = abs ~/ 100;
  final fraction = abs % 100;
  return fraction == 0
      ? '$whole'
      : '$whole.${fraction.toString().padLeft(2, '0')}';
}

class EditAccountScreen extends ConsumerStatefulWidget {
  const EditAccountScreen({super.key, required this.account});

  final LedgerAccount account;

  @override
  ConsumerState<EditAccountScreen> createState() => _EditAccountScreenState();
}

class _EditAccountScreenState extends ConsumerState<EditAccountScreen> {
  bool _hasEdits = false;
  void _edit(VoidCallback change) => setState(() {
    _hasEdits = true;
    change();
  });

  void _markEdited() {
    if (!_hasEdits) _edit(() {});
  }

  final _form = GlobalKey<FormState>();
  LedgerAccount get account => widget.account;
  late String _name = account.name;
  late final _nameField = TextEditingController(text: account.name);
  late final _opening = TextEditingController(
    text: _formatOpeningRupees(account.openingPaise),
  );
  late String _icon = account.isGoldInvestment
      ? 'gold'
      : account.investmentProduct?.name ?? account.icon;
  late GoldInvestmentType? _goldType = account.goldInvestmentType;
  late OfflineGoldPlanDetails _goldDetails;
  bool get _offlinePlan =>
      _icon == 'gold' && _goldType == GoldInvestmentType.offlinePlan;
  TermDepositType? get _depositType => TermDepositType.fromIcon(_icon);
  bool get _owed => account.kind == AccountKind.liability;
  bool get _isInvestment =>
      _icon == 'invest' ||
      _depositType != null ||
      _icon == 'gold' ||
      _product != null;

  /// Loan accounts other than gold pledges, which keep their own screen.
  bool get _loan =>
      account.kind == AccountKind.liability &&
      _icon == 'loan' &&
      !ref
          .read(bookControllerProvider)
          .goldLoans
          .any((loan) => loan.id == account.id);
  InvestmentProduct? get _product => InvestmentProduct.fromKey(_icon);
  late var _productDraft = InvestmentProductDraft(account.bankDetails);
  String get _accountIcon => _product != null
      ? 'invest'
      : _icon == 'gold'
      ? _goldType?.icon ?? _icon
      : _icon;
  String? get _suggestedName =>
      _product?.label ??
      suggestedInvestmentName(
        _accountIcon,
        bank: _bank.bankName,
        jeweller: _goldDetails.jeweller,
      );
  String? _originalSuggestedName;
  late DateTime? _maturity;
  late String _annualRate;
  late bool _maturityLocked;
  bool _loadedTerms = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_loadedTerms) return;
    final app = ref.read(bookControllerProvider);
    _maturity = app.accountMaturity(account);
    _goldDetails =
        app.offlineGoldPlanDetails(account) ?? const OfflineGoldPlanDetails();
    _originalSuggestedName =
        _product?.label ??
        suggestedInvestmentName(
          account.icon,
          bank: account.bankDetails?.bankName ?? '',
          jeweller: _goldDetails.jeweller,
        );
    _maturityLocked = app.depositPayout(account) != null;
    final rate = app.depositAnnualRate(account);
    _annualRate = rate == null ? '' : depositRateText(rate);
    _loadedTerms = true;
  }

  late bool _archived = account.archived;
  late final _card = CardDetailsDraft(account.cardDetails);
  late final _bank = BankDetailsDraft(account.bankDetails);

  void _save() {
    if (!validateVisibleFields(_form)) return;
    final opening = optionalRupees(_opening.text)!;
    final signedOpening = _owed ? -opening : opening;
    ref
        .read(bookControllerProvider)
        .editAccount(
          account,
          _suggestedName != null &&
                  (_name.trim().isEmpty ||
                      _name.trim() == _originalSuggestedName)
              ? _suggestedName!
              : _name,
          signedOpening,
          icon: _accountIcon,
          archived: _archived,
          cardDetails: account.kind == AccountKind.liability && _icon == 'card'
              ? _card.build()
              : null,
          bankDetails: _product != null
              ? _productDraft.build(_product!)
              : account.kind == AccountKind.asset && _icon == 'bank'
              ? _bank.build()
              : _loan
              ? _bank.build()
              : _depositType != null
              ? _bank.build(includeType: false)
              : _accountIcon == GoldInvestmentType.digital.icon &&
                    _bank.bankName.trim().isNotEmpty
              ? _bank.build(includeType: false)
              : _icon == 'gold'
              ? null
              : const BankDetails(),
          offlineGoldPlan: _offlinePlan ? _goldDetails : null,
          depositTerms: _depositType == null
              ? null
              : DepositTerms(
                  maturity: _maturity,
                  annualRateBasisPoints: parseDepositRate(_annualRate),
                ),
        );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final app = ref.read(bookControllerProvider);
    final device = ref.read(deviceServicesProvider);
    final pending = app.pendingFundingPlansForDeletion(account);
    final planNotice = switch (pending.length) {
      0 => '',
      1 => '\n\nThis also removes its unrecorded funding plan.',
      final count =>
        '\n\nThis also removes its $count unrecorded funding plans.',
    };
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Delete account?'),
        content: Text(
          'Delete ${account.name} and its opening balance permanently?$planNotice',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    if (app.deleteAccount(account, confirmedFundingPlans: pending)) {
      for (final plan in pending) {
        device?.cancelReminder(plan).catchError((_) {});
      }
      Navigator.pop(context, true);
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This account can no longer be deleted.')),
      );
    }
  }

  Future<void> _pickCatalogueCard() async {
    final card = await showCardCataloguePicker(
      context,
      bank: _card.providerBank,
    );
    if (card == null || !mounted) return;
    _edit(() {
      _name = card.name;
      _nameField.text = card.name;
      _card.applyCatalogueCard(card);
    });
  }

  @override
  void dispose() {
    _nameField.dispose();
    _opening.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reason = ref
        .watch(bookStateProvider)
        .controller
        .accountDeletionBlock(account);
    final catalogue =
        ref.watch(cardCatalogueProvider).value ?? CardCatalogue.empty;
    final matchedCard = _icon == 'card'
        ? catalogue.match(
            name: _name,
            bank: _card.providerBank,
            coBrand: _card.coBrand,
            catalogueCard: _card.catalogueCard,
          )
        : null;
    final legacyDeposit = _icon == 'bank' && _maturity != null;
    return FormPage(
      formKey: _form,
      hasEdits: _hasEdits,
      onChanged: _markEdited,
      eyebrow: 'Account details',
      title: 'Edit account',
      subtitle: 'Update the details for this account.',
      saveLabel: 'Save',
      onSave: _save,
      children: [
        TextFormField(
          controller: _nameField,
          onChanged: (value) => _edit(() => _name = value),
          decoration: InputDecoration(
            labelText: _icon == 'card' ? 'Card name' : 'Account name',
            hintText: _suggestedName,
            suffixIcon: _icon == 'card'
                ? IconButton(
                    key: const ValueKey('card-catalogue-picker'),
                    tooltip: 'Choose from card list',
                    icon: const Icon(Icons.style_outlined),
                    onPressed: _pickCatalogueCard,
                  )
                : null,
            prefixIcon: matchedCard?.artworkUrl != null
                ? Padding(
                    padding: const EdgeInsets.all(8),
                    child: CardArtwork(
                      matchedCard!,
                      width: 42,
                      radius: 5,
                      fallback: AccountBadge(account, size: 24),
                    ),
                  )
                : Padding(
                    padding: const EdgeInsets.all(12),
                    child: AccountBadge(account, size: 24),
                  ),
          ),
          validator: (s) => _suggestedName == null && (s ?? '').trim().isEmpty
              ? 'Enter a name'
              : null,
        ),
        const SizedBox(height: 12),
        if (account.goldInvestmentType != GoldInvestmentType.offlinePlan) ...[
          AccountTypeField(
            value: _icon,
            kind: account.kind,
            personal: account.visibility == Visibility.private,
            onlyTermDeposits: account.termDepositType != null,
            onChanged: (type) => _edit(() {
              if ((type == 'loan') != (_icon == 'loan')) {
                _bank.accountType = null;
              }
              if (_icon != type) _productDraft = InvestmentProductDraft();
              _icon = type;
            }),
          ),
          const SizedBox(height: 14),
        ],
        if (_icon == 'gold' &&
            account.goldInvestmentType != GoldInvestmentType.offlinePlan) ...[
          GoldTypeField(
            type: _goldType,
            personal: account.visibility == Visibility.private,
            allowUnclassified: account.icon == 'gold',
            onChanged: (type) => _edit(() => _goldType = type),
          ),
          const SizedBox(height: 14),
        ],
        if (_product case final product?) ...[
          InvestmentProductFields(
            key: ValueKey(product),
            product: product,
            draft: _productDraft,
          ),
          const SizedBox(height: 14),
        ],
        if (_accountIcon == GoldInvestmentType.digital.icon) ...[
          BankFields(
            key: const ValueKey('gold-platform'),
            draft: _bank,
            bankOnly: true,
            product: GoldInvestmentType.digital.icon,
            onChanged: () => _edit(() {}),
          ),
          const SizedBox(height: 14),
        ],
        if (_offlinePlan) ...[
          OfflineGoldPlanFields(
            details: _goldDetails,
            onChanged: (details) => _edit(() => _goldDetails = details),
          ),
          const SizedBox(height: 14),
        ],
        if (_depositType != null) ...[
          BankFields(
            draft: _bank,
            bankOnly: true,
            product: _depositType!.icon,
            onChanged: () => _edit(() {}),
          ),
          const SizedBox(height: 14),
          DepositFields(
            maturity: _maturity,
            annualRate: _annualRate,
            maturityLocked: _maturityLocked,
            onMaturity: (date) => _edit(() => _maturity = date),
            onAnnualRate: (rate) => _annualRate = rate,
          ),
          const SizedBox(height: 14),
        ],
        if (_loan) ...[
          LoanFields(draft: _bank, onChanged: () => _edit(() {})),
          const SizedBox(height: 14),
        ],
        if (account.kind == AccountKind.liability && _icon == 'card') ...[
          CardFields(draft: _card, onChanged: () => _edit(() {})),
          const SizedBox(height: 14),
        ],
        if (account.kind == AccountKind.asset && _icon == 'bank') ...[
          BankFields(
            draft: _bank,
            bankOnly: legacyDeposit,
            onChanged: () => _edit(() {}),
          ),
          const SizedBox(height: 14),
        ],
        AmountField(
          key: const ValueKey('edit-opening-balance'),
          controller: _opening,
          labelText: _owed
              ? 'Opening balance owed (optional)'
              : _isInvestment
              ? 'Existing / opening balance (optional)'
              : 'Opening balance (optional)',
          helperText: _isInvestment
              ? 'Existing value before records added here, or leave empty for ₹0'
              : 'Starting balance before records added here',
          validator: (v) => optionalRupees(v ?? '') == null
              ? 'Enter an amount like 2500 or 99.50'
              : null,
        ),
        const SizedBox(height: 14),
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Archive account'),
          subtitle: const Text('Keep history; hide from new records.'),
          value: _archived,
          onChanged: (value) => _edit(() => _archived = value),
        ),
        const SizedBox(height: 24),
        const Divider(),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          onPressed: reason == null ? _delete : null,
          icon: const Icon(Icons.delete_outline),
          label: const Text('Delete account'),
        ),
        if (reason != null) Text(reason),
      ],
    );
  }
}
