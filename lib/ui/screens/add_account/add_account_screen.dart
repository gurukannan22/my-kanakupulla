import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../dues/dues_screen.dart' show remindAboutCard;
import '../../common/undo_snack.dart';
import '../setup/add_records_sheet.dart';
import '../../../domain/bank_details.dart';
import '../../../domain/card_catalogue.dart';
import '../../../domain/gold_investment.dart';
import '../../../domain/investment_funding.dart';
import '../../../domain/investment_product.dart';
import '../../common/investment_product_fields.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart' show editableRupees;
import '../../../domain/term_deposit.dart';
import '../../../domain/planned_payment.dart';
import '../../common/account_type_field.dart';
import '../../common/book_scope.dart';
import '../../common/bank_fields.dart';
import '../../common/loan_fields.dart';
import '../../common/card_catalogue_picker.dart';
import '../../common/card_fields.dart';
import '../../common/creation_fields.dart';
import '../../common/deposit_fields.dart';
import '../../common/form_page.dart';
import '../../common/gold_investment_fields.dart';
import '../../common/gold_value_fields.dart';
import '../../common/investment_funding_fields.dart';
import '../../common/space_picker.dart';
import '../../common/amount_field.dart';
import '../../common/control_animation.dart';
import '../../../domain/loan_type.dart';
import '../gold_loans/gold_loans_screen.dart';
import '../../common/page_tint.dart';

Future<void> openAddAccount(
  BuildContext context, {
  String initialType = 'bank',
  bool fromPlannedPayment = false,
  bool investmentsOnly = false,
  bool? initiallyTogether,
  BankDetails? loanDetails,
  GoalInstalments? forGoal,
}) => Navigator.of(context).push(
  SnappyPageRoute(
    fullscreenDialog: true,
    builder: (_) => AddAccountScreen(
      initialType: initialType,
      investmentsOnly: investmentsOnly,
      fromPlannedPayment: fromPlannedPayment,
      initiallyTogether: initiallyTogether,
      loanDetails: loanDetails,
      forGoal: forGoal,
    ),
  ),
);

/// Monthly payments to start for a goal, and when they end.
typedef GoalInstalments = ({String id, int amountPaise, DateTime? maturity});

class AddAccountScreen extends ConsumerStatefulWidget implements TintedPage {
  const AddAccountScreen({
    super.key,
    this.initialType = 'bank',
    this.fromPlannedPayment = false,
    this.investmentsOnly = false,
    this.initiallyTogether,
    this.loanDetails,
    this.forGoal,
  });
  final String initialType;
  final bool fromPlannedPayment;
  final bool investmentsOnly;
  final bool? initiallyTogether;

  /// Fills in the payments that a goal suggested.
  final GoalInstalments? forGoal;

  /// Carried back from the gold pledge form when another loan type is picked.
  final BankDetails? loanDetails;
  @override
  Color pageTint(BuildContext context) =>
      AccountTypeTiles.colorOf(investmentsOnly ? 'invest' : initialType);

  @override
  ConsumerState<AddAccountScreen> createState() => _AddAccountScreenState();
}

class _AddAccountScreenState extends ConsumerState<AddAccountScreen> {
  bool _hasEdits = false;
  void _edit(VoidCallback change) => setState(() {
    _hasEdits = true;
    change();
  });

  void _markEdited() {
    if (!_hasEdits) _edit(() {});
  }

  final _form = GlobalKey<FormState>();
  final _name = TextEditingController();
  final _balance = TextEditingController();
  final _card = CardDetailsDraft();
  late final _bank = BankDetailsDraft(widget.loanDetails);
  late final _funding = InvestmentFundingDraft()
    ..enabled =
        _depositType == TermDepositType.recurring || widget.forGoal != null;

  @override
  void initState() {
    super.initState();
    final plan = widget.forGoal;
    if (plan == null) return;
    _maturity = plan.maturity;
    // The first payment is today's, and it is still to be made.
    _funding
      ..goalId = plan.id
      ..amount = plan.amountPaise > 0 ? editableRupees(plan.amountPaise) : ''
      ..date = DateUtils.dateOnly(DateTime.now())
      ..paidCount = 0;
  }

  final _gold = GoldHoldingDraft();

  /// Digital or physical gold in the private book is held by weight.
  bool _byWeight(bool together) =>
      !together &&
      _type == 'gold' &&
      (_goldType == GoldInvestmentType.digital ||
          _goldType == GoldInvestmentType.physical);

  InvestmentProduct? get _product => InvestmentProduct.fromKey(_type);
  var _productDraft = InvestmentProductDraft();
  String get _accountIcon => _product != null
      ? 'invest'
      : _type == 'gold'
      ? _goldType?.icon ?? _type
      : _type;
  PaymentPreset? get _fundingPreset =>
      investmentFundingPreset(_accountIcon, product: _product);

  /// What this investment already holds. An RD without a balance starts with
  /// the instalments already paid.
  int? get _heldPaise =>
      _depositType == TermDepositType.recurring && _balance.text.trim().isEmpty
      ? null
      : optionalRupees(_balance.text) ?? 0;
  bool get _once => _depositType == TermDepositType.fixed;
  String? get _suggestedName => _type == 'loan'
      ? suggestedLoanName(_bank.accountType, _bank.bankName)
      : _product?.label ??
            suggestedInvestmentName(
              _accountIcon,
              bank: _bank.bankName,
              jeweller: _goldDetails.jeweller,
            );

  bool _canSchedule(bool together) =>
      !widget.fromPlannedPayment && !together && _fundingPreset != null;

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
  late String _type = widget.investmentsOnly && widget.initialType == 'bank'
      ? 'invest'
      : _goldType == null
      ? widget.initialType
      : 'gold';
  bool get _offlinePlan =>
      _type == 'gold' && _goldType == GoldInvestmentType.offlinePlan;
  OfflineGoldPlanDetails _goldDetails = const OfflineGoldPlanDetails();
  TermDepositType? get _depositType => TermDepositType.fromIcon(_type);
  late bool? _together = _depositType == null && !_fromOfflinePlan
      ? widget.initiallyTogether
      : false;
  DateTime? _maturity;
  String _annualRate = '';

  bool get _owed => _type == 'card' || _type == 'loan';
  bool get _isInvestment =>
      _type == 'invest' ||
      _depositType != null ||
      _type == 'gold' ||
      _product != null;

  Future<void> _pickCatalogueCard() async {
    final card = await showCardCataloguePicker(
      context,
      bank: _card.providerBank,
    );
    if (card == null || !mounted) return;
    _edit(() {
      _name.text = card.name;
      _card.applyCatalogueCard(card);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _balance.dispose();
    _gold.dispose();
    super.dispose();
  }

  void _save() {
    if (!validateVisibleFields(_form)) return;
    final app = ref.read(bookControllerProvider);
    if (widget.investmentsOnly &&
        widget.initiallyTogether == true &&
        !app.linked) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This Together space is closed.')),
      );
      return;
    }
    final together = app.linked && (_together ?? app.together);
    final typedName = _name.text.trim();
    final suggested = _suggestedName;
    final name =
        suggested != null && (typedName.isEmpty || typedName == _autoName)
        ? suggested
        : typedName;
    final depositType = !together ? _depositType : null;
    final funding = _canSchedule(together)
        ? _funding.build(
            sources: app
                .investmentFundingSources(
                  _fundingPreset!,
                  depositBank: _bank.bankName,
                )
                .toList(),
            once: _once,
            goals: _fundingGoals(app.allGoals),
            balancePaise: _heldPaise,
          )
        : null;
    final paise = _heldPaise == null && funding != null
        ? funding.amountPaise * funding.paidCount
        : optionalRupees(_balance.text)!;
    final id = newFormId('a');
    final saved = app.addAccount(
      LedgerAccount(
        id: id,
        name: name,
        kind: _owed ? AccountKind.liability : AccountKind.asset,
        ownerId: 'me',
        visibility: together ? Visibility.shared : Visibility.private,
        openingPaise: _owed ? -paise : paise,
        icon: _accountIcon,
        cardDetails: _type == 'card' ? _card.build() : null,
        bankDetails: _product != null
            ? _productDraft.build(_product!)
            : _type == 'bank' || _type == 'loan'
            ? (_bank.build().isEmpty ? null : _bank.build())
            : (depositType != null ||
                      _accountIcon == GoldInvestmentType.digital.icon) &&
                  _bank.bankName.trim().isNotEmpty
            ? _bank.build(includeType: false)
            : null,
      ),
      offlineGoldPlan: _offlinePlan ? _goldDetails : null,
      funding: funding,
      goldHolding: _byWeight(together)
          ? _gold.build(digital: _goldType == GoldInvestmentType.digital)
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
    if (_type == 'card' && _card.due != null) remindAboutCard(ref, id);
    final canImport = !together && (_type == 'bank' || _type == 'card');
    final navigator = Navigator.of(context)..pop();
    showWithActions(messenger, '$name added.', {
      if (canImport)
        'Add its records': () {
          if (navigator.mounted) showAddRecords(navigator.context, id, name);
        },
    });
  }

  /// Continues in the same form that Gold loans uses, with what is typed.
  void _openPledge() => Navigator.of(context).pushReplacement(
    SnappyPageRoute(
      fullscreenDialog: true,
      builder: (_) => PledgeForm(
        lender: _bank.bankName,
        reference: _bank.accountNumber,
        principalPaise: optionalRupees(_balance.text),
        onOtherLoan: (context, type, lender, reference) =>
            Navigator.of(context).pushReplacement(
              SnappyPageRoute(
                fullscreenDialog: true,
                builder: (_) => AddAccountScreen(
                  initialType: 'loan',
                  loanDetails: BankDetails(
                    accountType: type.label,
                    bankName: lender.isEmpty ? null : lender,
                    accountNumber: reference.isEmpty ? null : reference,
                  ),
                ),
              ),
            ),
      ),
    ),
  );

  void _changeType(String type) => _edit(() {
    final wasRecurring = _depositType == TermDepositType.recurring;
    if ((type == 'loan') != (_type == 'loan')) {
      _bank.accountType = null;
    }
    if (_type != type) _productDraft = InvestmentProductDraft();
    _type = type;
    if (wasRecurring != (_depositType == TermDepositType.recurring)) {
      _funding.enabled = _depositType == TermDepositType.recurring;
      if (_funding.enabled) _funding.interval = 1;
    }
  });

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final catalogue =
        ref.watch(cardCatalogueProvider).value ?? CardCatalogue.empty;
    final matchedCard = _type == 'card'
        ? catalogue.match(
            name: _name.text,
            bank: _card.providerBank,
            coBrand: _card.coBrand,
            catalogueCard: _card.catalogueCard,
          )
        : null;
    final together = app.linked && (_together ?? app.together);
    return PageTint.scope(
      color: AccountTypeTiles.colorOf(_type),
      child: FormPage(
        formKey: _form,
        hasEdits: _hasEdits,
        onChanged: _markEdited,
        title: widget.investmentsOnly
            ? 'Add investment'
            : _fromOfflinePlan
            ? 'Add offline gold plan'
            : 'New account',
        subtitle: _fromOfflinePlan
            ? 'Track instalments you pay to the jeweller before purchase.'
            : null,
        saveLabel: widget.investmentsOnly
            ? 'Add investment'
            : _fromOfflinePlan
            ? 'Add plan'
            : 'Add account',
        onSave: _save,
        hero: _fromOfflinePlan || widget.investmentsOnly
            ? null
            : AccountTypeTiles(value: _type, onChanged: _changeType),
        children: [
          if (!_fromOfflinePlan && _isInvestment) ...[
            AccountTypeField(
              value: _type,
              personal: !together,
              productOnly: true,
              onChanged: _changeType,
            ),
            const SizedBox(height: 14),
          ],
          if (_type == 'gold' && !_fromOfflinePlan) ...[
            GoldTypeField(
              type: _goldType,
              personal: !together,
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
          if (_depositType != null) ...[
            BankFields(
              draft: _bank,
              bankOnly: true,
              product: _depositType!.icon,
              onChanged: () => _edit(() {}),
            ),
            const SizedBox(height: 14),
          ],
          if (_type == 'loan') ...[
            LoanFields(
              draft: _bank,
              onChanged: () {
                _edit(() {});
                // Gold loans are private pledges with their own form.
                if (!together &&
                    LoanType.fromLabel(_bank.accountType) == LoanType.gold) {
                  _openPledge();
                }
              },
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
          if (_type == 'card') ...[
            CardListField(card: matchedCard, onPick: _pickCatalogueCard),
            const SizedBox(height: 14),
          ],
          if (_type == 'bank') ...[
            BankFields(
              draft: _bank,
              bankOnly: true,
              label: 'Bank',
              onChanged: () => _edit(() {}),
              onBankPicked: (bank) {
                final current = _name.text.trim();
                if (current.isEmpty || current == _autoName) {
                  _name.text = bank;
                  _autoName = bank;
                }
              },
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
                    if (_card.coBrand != before || matchedCard != null) {
                      _edit(() {});
                    } else if (catalogue.match(
                          name: value,
                          bank: _card.providerBank,
                          coBrand: _card.coBrand,
                          catalogueCard: _card.catalogueCard,
                        ) !=
                        null) {
                      _edit(() {});
                    }
                  }
                : null,
            validator: (v) =>
                _suggestedName == null && (v == null || v.trim().isEmpty)
                ? 'Give the account a name'
                : null,
          ),
          const SizedBox(height: 14),
          if (_byWeight(together)) ...[
            GoldValueFields(
              draft: _gold,
              digital: _goldType == GoldInvestmentType.digital,
              value: _balance,
              onChanged: _markEdited,
            ),
            const SizedBox(height: 14),
          ],
          AmountField(
            key: const ValueKey('add-account-balance'),
            controller: _balance,
            labelText: _owed
                ? 'Amount you owe now'
                : _byWeight(together)
                ? 'Worth now (optional)'
                : _isInvestment
                ? 'Existing balance (optional)'
                : 'Current balance',
            helperText: _isInvestment
                ? 'Enter what you already hold for an existing investment, or leave empty for ₹0'
                : 'Leave empty to start at ₹0',
            validator: (v) => optionalRupees(v ?? '') == null
                ? 'Enter an amount like 2500 or 99.50'
                : null,
          ),
          if (_depositType != null && !together) ...[
            const SizedBox(height: 16),
            DepositFields(
              maturity: _maturity,
              annualRate: _annualRate,
              onMaturity: (date) => _edit(() => _maturity = date),
              onAnnualRate: (rate) => _annualRate = rate,
            ),
          ],
          if (_canSchedule(together)) ...[
            const SizedBox(height: 16),
            ListenableBuilder(
              listenable: _balance,
              builder: (context, _) => InvestmentFundingFields(
                onToggle: _markEdited,
                draft: _funding,
                sources: app
                    .investmentFundingSources(
                      _fundingPreset!,
                      depositBank: _bank.bankName,
                    )
                    .toList(),
                goals: _fundingGoals(app.allGoals),
                ends: _offlinePlan ? _goldDetails.maturity : _maturity,
                once: _once,
                recurringDeposit: _depositType == TermDepositType.recurring,
                balancePaise: _heldPaise,
              ),
            ),
          ],
          if (_type == 'card') ...[
            const SizedBox(height: 18),
            CardFields(draft: _card, onChanged: () => _edit(() {})),
          ],
          if (_type == 'bank') ...[
            const SizedBox(height: 22),
            BankFields(
              draft: _bank,
              detailsOnly: true,
              onChanged: () => _edit(() {}),
            ),
          ],
          if (app.linked && !_fromOfflinePlan && !widget.investmentsOnly)
            SpacePicker(
              together: _together ?? app.together,
              onChanged: (v) => _edit(() {
                _together = v;
                if (v &&
                    (_offlinePlan ||
                        _goldType == GoldInvestmentType.physical)) {
                  _goldType = null;
                }
                if (v && _depositType != null) {
                  _type = 'bank';
                }
              }),
            ),
        ],
      ),
    );
  }
}
