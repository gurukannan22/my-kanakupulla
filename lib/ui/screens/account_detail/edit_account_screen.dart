import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/bank_details.dart';
import '../../../domain/gold_investment.dart';
import '../../../domain/investment_funding.dart';
import '../../../domain/ledger.dart';
import '../../../domain/term_deposit.dart';
import '../../common/account_identity.dart';
import '../../common/account_type_field.dart';
import '../../common/book_scope.dart';
import '../../common/bank_fields.dart';
import '../../common/card_fields.dart';
import '../../common/deposit_fields.dart';
import '../../common/app_services.dart';
import '../../common/form_page.dart';
import '../../common/gold_investment_fields.dart';

class EditAccountScreen extends ConsumerStatefulWidget {
  const EditAccountScreen({super.key, required this.account});

  final LedgerAccount account;

  @override
  ConsumerState<EditAccountScreen> createState() => _EditAccountScreenState();
}

class _EditAccountScreenState extends ConsumerState<EditAccountScreen> {
  final _form = GlobalKey<FormState>();
  LedgerAccount get account => widget.account;
  late String _name = account.name;
  late String _icon = account.isGoldInvestment ? 'gold' : account.icon;
  late GoldInvestmentType? _goldType = account.goldInvestmentType;
  late OfflineGoldPlanDetails _goldDetails;
  bool get _offlinePlan =>
      _icon == 'gold' && _goldType == GoldInvestmentType.offlinePlan;
  TermDepositType? get _depositType => TermDepositType.fromIcon(_icon);
  String get _accountIcon => _icon == 'gold' ? _goldType?.icon ?? _icon : _icon;
  String? get _suggestedName => suggestedInvestmentName(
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
    _originalSuggestedName = suggestedInvestmentName(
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
    ref
        .read(bookControllerProvider)
        .editAccount(
          account,
          _suggestedName != null &&
                  (_name.trim().isEmpty ||
                      _name.trim() == _originalSuggestedName)
              ? _suggestedName!
              : _name,
          account.openingPaise,
          icon: _accountIcon,
          archived: _archived,
          cardDetails: account.kind == AccountKind.liability && _icon == 'card'
              ? _card.build()
              : null,
          bankDetails: account.kind == AccountKind.asset && _icon == 'bank'
              ? _bank.build()
              : _depositType != null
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

  @override
  Widget build(BuildContext context) {
    final reason = ref
        .watch(bookStateProvider)
        .controller
        .accountDeletionBlock(account);
    final legacyDeposit = _icon == 'bank' && _maturity != null;
    return FormPage(
      formKey: _form,
      eyebrow: 'Account details',
      title: 'Edit account',
      subtitle: 'Update the details for this account.',
      saveLabel: 'Save',
      onSave: _save,
      children: [
        TextFormField(
          initialValue: _name,
          onChanged: (value) => _name = value,
          decoration: InputDecoration(
            labelText: _icon == 'card' ? 'Card name' : 'Account name',
            hintText: _suggestedName,
            prefixIcon: Padding(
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
            onChanged: (type) => setState(() => _icon = type),
          ),
          const SizedBox(height: 14),
        ],
        if (_icon == 'gold' &&
            account.goldInvestmentType != GoldInvestmentType.offlinePlan) ...[
          GoldTypeField(
            type: _goldType,
            personal: account.visibility == Visibility.private,
            allowUnclassified: account.icon == 'gold',
            onChanged: (type) => setState(() => _goldType = type),
          ),
          const SizedBox(height: 14),
        ],
        if (_offlinePlan) ...[
          OfflineGoldPlanFields(
            details: _goldDetails,
            onChanged: (details) => setState(() => _goldDetails = details),
          ),
          const SizedBox(height: 14),
        ],
        if (_depositType != null) ...[
          BankFields(
            draft: _bank,
            bankOnly: true,
            product: _depositType!.icon,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 14),
          DepositFields(
            maturity: _maturity,
            annualRate: _annualRate,
            maturityLocked: _maturityLocked,
            onMaturity: (date) => setState(() => _maturity = date),
            onAnnualRate: (rate) => _annualRate = rate,
          ),
          const SizedBox(height: 14),
        ],
        if (account.kind == AccountKind.liability && _icon == 'card') ...[
          CardFields(draft: _card, onChanged: () => setState(() {})),
          const SizedBox(height: 14),
        ],
        if (account.kind == AccountKind.asset && _icon == 'bank') ...[
          BankFields(
            draft: _bank,
            bankOnly: legacyDeposit,
            onChanged: () => setState(() {}),
          ),
          const SizedBox(height: 14),
        ],
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: const Text('Archive account'),
          subtitle: const Text('Keep history; hide from new records.'),
          value: _archived,
          onChanged: (value) => setState(() => _archived = value),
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
