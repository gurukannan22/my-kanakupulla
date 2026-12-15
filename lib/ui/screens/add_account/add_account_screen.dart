import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/gold_investment.dart';
import '../../../domain/investment_funding.dart';
import '../../../domain/ledger.dart';
import '../../../domain/term_deposit.dart';
import '../../common/account_type_field.dart';
import '../../common/book_scope.dart';
import '../../common/bank_fields.dart';
import '../../common/card_fields.dart';
import '../../common/creation_fields.dart';
import '../../common/deposit_fields.dart';
import '../../common/form_page.dart';
import '../../common/gold_investment_fields.dart';
import '../../common/investment_funding_fields.dart';
import '../../common/space_picker.dart';
import '../../common/amount_field.dart';

Future<void> openAddAccount(
  BuildContext context, {
  String initialType = 'bank',
  bool fromPlannedPayment = false,
}) => Navigator.of(context).push(
  MaterialPageRoute(
    fullscreenDialog: true,
    builder: (_) => AddAccountScreen(
      initialType: initialType,
      fromPlannedPayment: fromPlannedPayment,
    ),
  ),
);

class AddAccountScreen extends ConsumerStatefulWidget {
  const AddAccountScreen({
    super.key,
    this.initialType = 'bank',
    this.fromPlannedPayment = false,
  });
  final String initialType;
  final bool fromPlannedPayment;
  @override
  ConsumerState<AddAccountScreen> createState() => _AddAccountScreenState();
}

class _AddAccountScreenState extends ConsumerState<AddAccountScreen> {
  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _balance = TextEditingController();
  final _card = CardDetailsDraft();
  final _bank = BankDetailsDraft();
  late final _funding = InvestmentFundingDraft()
    ..enabled = _depositType == TermDepositType.recurring;

  String get _accountIcon => _type == 'gold' ? _goldType?.icon ?? _type : _type;
  bool get _once => _depositType == TermDepositType.fixed;
  String? get _suggestedName => suggestedInvestmentName(
    _accountIcon,
    bank: _bank.bankName,
    jeweller: _goldDetails.jeweller,
  );

  bool _canSchedule(bool together) =>
      !widget.fromPlannedPayment &&
      !together &&
      investmentFundingPreset(_accountIcon) != null;

  List<Goal> _fundingGoals(Iterable<Goal> goals) => goals
      .where(
        (g) =>
            g.workspaceId == 'me' && g.active && (!g.isGold || _type == 'gold'),
      )
      .toList();

  /// The name filled in from the picked bank, replaced if another is picked.
  String? _autoName;
  bool get _fromOfflinePlan =>
      widget.initialType == GoldInvestmentType.offlinePlan.icon;
  late GoldInvestmentType? _goldType = GoldInvestmentType.fromIcon(
    widget.initialType,
  );
  late String _type = _goldType == null ? widget.initialType : 'gold';
  bool get _offlinePlan =>
      _type == 'gold' && _goldType == GoldInvestmentType.offlinePlan;
  OfflineGoldPlanDetails _goldDetails = const OfflineGoldPlanDetails();
  TermDepositType? get _depositType => TermDepositType.fromIcon(_type);
  late bool? _together = _depositType == null && !_fromOfflinePlan
      ? null
      : false;
  DateTime? _maturity;
  String _annualRate = '';

  bool get _owed => _type == 'card' || _type == 'loan';

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    super.dispose();
  }

  void _save() {
    if (!validateVisibleFields(_form)) return;
    final app = ref.read(bookControllerProvider);
    final together = app.linked && (_together ?? app.together);
    final paise = optionalRupees(_balance.text)!;
    final typedName = _name.text.trim();
    final suggested = _suggestedName;
    final name =
        suggested != null && (typedName.isEmpty || typedName == _autoName)
        ? suggested
        : typedName;
    final depositType = !together ? _depositType : null;
    final saved = app.addAccount(
      LedgerAccount(
        id: newFormId('a'),
        name: name,
        kind: _owed ? AccountKind.liability : AccountKind.asset,
        ownerId: 'me',
        visibility: together ? Visibility.shared : Visibility.private,
        openingPaise: _owed ? -paise : paise,
        icon: _accountIcon,
        cardDetails: _type == 'card' ? _card.build() : null,
        bankDetails: _type == 'bank'
            ? (_bank.build().isEmpty ? null : _bank.build())
            : depositType != null && _bank.bankName.trim().isNotEmpty
            ? _bank.build(includeType: false)
            : null,
      ),
      offlineGoldPlan: _offlinePlan ? _goldDetails : null,
      funding: _canSchedule(together)
          ? _funding.build(
              sources: app.investmentFundingSources.toList(),
              once: _once,
              goals: _fundingGoals(app.allGoals),
            )
          : null,
      depositTerms: depositType == null
          ? null
          : DepositTerms(
              maturity: _maturity,
              annualRateBasisPoints: parseDepositRate(_annualRate),
            ),
    );
    final messenger = ScaffoldMessenger.of(context);
    if (!saved) {
      messenger.showSnackBar(
        const SnackBar(
          content: Text('Check the payment account and due date.'),
        ),
      );
      return;
    }
    Navigator.pop(context);
    messenger.showSnackBar(SnackBar(content: Text('$name added.')));
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final together = app.linked && (_together ?? app.together);
    return FormPage(
      formKey: _form,
      eyebrow: 'New account',
      title: _fromOfflinePlan ? 'Add offline gold plan' : 'Add an account.',
      subtitle: _fromOfflinePlan
          ? 'Track instalments you pay to the jeweller before purchase.'
          : 'A place your money lives, or money you owe.',
      saveLabel: _fromOfflinePlan ? 'Add plan' : 'Add account',
      onSave: _save,
      children: [
        if (!_fromOfflinePlan) ...[
          AccountTypeField(
            value: _type,
            personal: !together,
            onChanged: (type) => setState(() {
              final wasRecurring = _depositType == TermDepositType.recurring;
              _type = type;
              if (wasRecurring != (_depositType == TermDepositType.recurring)) {
                _funding.enabled = _depositType == TermDepositType.recurring;
                if (_funding.enabled) _funding.interval = 1;
              }
            }),
          ),
          const SizedBox(height: 20),
        ],
        if (_type == 'gold' && !_fromOfflinePlan) ...[
          GoldTypeField(
            type: _goldType,
            personal: !together,
            onChanged: (type) => setState(() => _goldType = type),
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
        ],
        if (_offlinePlan) ...[
          OfflineGoldPlanFields(
            details: _goldDetails,
            onChanged: (details) => setState(() => _goldDetails = details),
          ),
          const SizedBox(height: 14),
        ],
        TextFormField(
          controller: _name,
          textCapitalization: TextCapitalization.words,
          decoration: InputDecoration(
            labelText: _type == 'card' ? 'Card name' : 'Account name',
            hintText: _suggestedName,
          ),
          onChanged: _type == 'card'
              ? (value) {
                  final before = _card.coBrand;
                  _card.maybeInferCoBrand(value);
                  if (_card.coBrand != before) setState(() {});
                }
              : null,
          validator: (v) =>
              _suggestedName == null && (v == null || v.trim().isEmpty)
              ? 'Give the account a name'
              : null,
        ),
        const SizedBox(height: 14),
        AmountField(
          controller: _balance,
          labelText: _owed
              ? 'Amount you owe now'
              : investmentFundingPreset(_accountIcon) != null
              ? 'Starting value (optional)'
              : 'Current balance',
          helperText: 'Leave empty to start at ₹0',
          validator: (v) => optionalRupees(v ?? '') == null
              ? 'Enter an amount like 2500 or 99.50'
              : null,
        ),
        if (_depositType != null && !together) ...[
          const SizedBox(height: 16),
          DepositFields(
            maturity: _maturity,
            annualRate: _annualRate,
            onMaturity: (date) => setState(() => _maturity = date),
            onAnnualRate: (rate) => _annualRate = rate,
          ),
        ],
        if (_canSchedule(together)) ...[
          const SizedBox(height: 16),
          InvestmentFundingFields(
            draft: _funding,
            sources: app.investmentFundingSources.toList(),
            goals: _fundingGoals(app.allGoals),
            ends: _offlinePlan ? _goldDetails.maturity : _maturity,
            once: _once,
            recurringDeposit: _depositType == TermDepositType.recurring,
          ),
        ],
        if (_type == 'card') ...[
          const SizedBox(height: 18),
          CardFields(draft: _card, onChanged: () => setState(() {})),
        ],
        if (_type == 'bank') ...[
          const SizedBox(height: 22),
          BankFields(
            draft: _bank,
            onChanged: () => setState(() {}),
            onBankPicked: (bank) {
              final current = _name.text.trim();
              if (current.isEmpty || current == _autoName) {
                _name.text = bank;
                _autoName = bank;
              }
            },
          ),
        ],
        if (app.linked && !_fromOfflinePlan)
          SpacePicker(
            together: _together ?? app.together,
            onChanged: (v) => setState(() {
              _together = v;
              if (v && _offlinePlan) _goldType = null;
              if (v && _depositType != null) {
                _type = 'bank';
              }
            }),
          ),
      ],
    );
  }
}
