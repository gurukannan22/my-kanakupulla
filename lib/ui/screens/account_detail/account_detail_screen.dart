import 'dart:math' as math;

import '../../common/k_progress.dart';
import '../../../domain/planner.dart';
import '../plan_editor/plan_editor.dart';
import '../planner/plan_card.dart';
import '../reports/stat_charts.dart' show ChartKey;
import '../planner/plan_presentation.dart' show planIcons;
import '../../common/menu_row.dart';
import '../entry_form/entry_form_screen.dart';
import '../../../application/dues.dart';
import '../dues/dues_screen.dart';
import '../../common/push_page.dart';
import '../../common/notice.dart';
import '../../common/empty_state.dart';
import '../../common/section_title.dart';
import '../../common/header_block.dart';
import '../../common/chosen_account.dart';
import '../../common/detail_row.dart';

import 'package:flutter/material.dart';

import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../gold_loans/gold_loans_screen.dart';

import 'package:flutter/services.dart';

import '../../../application/app_controller.dart';
import '../../../domain/account_credit.dart';
import '../../../domain/bank_details.dart';
import '../../../domain/card_catalogue.dart';
import '../../../domain/gold_investment.dart';
import '../../../domain/gold_weight.dart';
import '../../../domain/investment_worth.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart';
import '../../../domain/term_deposit.dart';
import '../../common/account_tile_color.dart';
import '../../common/account_identity.dart';
import '../../common/bank_logo.dart';
import '../../common/book_scope.dart';
import '../../common/card_brand.dart';
import '../../common/card_catalogue_picker.dart';
import '../../common/pill_choices.dart';
import '../../common/tx_row.dart';
import '../../theme.dart';
import 'deposit_maturity_card.dart';
import 'edit_account_screen.dart';
import 'jewellery_advance_card.dart';
import 'rd_progress_card.dart';
import 'investment_payments_card.dart';
import '../../common/amount_field.dart';
import '../../common/app_services.dart';
import '../../common/gold_value_fields.dart';
import '../../common/full_date.dart';
import '../../common/press_scale.dart';
import '../../common/animated_money.dart';
import '../../common/segment_gap.dart';
import '../../common/thumb_bar.dart';
import '../../common/add_action.dart';
import '../../common/page_tint.dart';
import '../../common/dialog_actions.dart';

part 'account_plans.dart';
part 'adjust_option.dart';
part 'balance_history.dart';
part 'bank_details_card.dart';
part 'credit_usage.dart';

String accountTypeLabel(LedgerAccount account) => switch (account.icon) {
  'cash' => 'Cash',
  'card' => 'Credit card',
  'invest' => account.investmentProduct?.label ?? 'Investment',
  'rd' || 'fd' => account.termDepositType?.label ?? 'Investment',
  'gold' => 'Gold',
  'digital-gold' ||
  'physical-gold' ||
  'gold-etf' ||
  'jewellery' => account.goldInvestmentType?.label ?? 'Gold',
  'loan' => account.loanType?.label ?? 'Loan',
  _ =>
    account.kind == AccountKind.liability
        ? 'Credit / Liability'
        : 'Savings account',
};

/// Bank and type for an account, network and last digits for a card.
String accountSubtitle(LedgerAccount account) {
  if (account.cardDetails case final card?) {
    return cardMetaSubtitle(card, compact: true) ?? accountTypeLabel(account);
  }
  final bank = account.bankDetails;
  return [?bank?.bankName, ?bank?.accountType]
      .where((s) => s.toLowerCase() != account.name.trim().toLowerCase())
      .join(' · ')
      .ifEmpty(accountTypeLabel(account));
}

class AccountDetailScreen extends ConsumerStatefulWidget implements TintedPage {
  const AccountDetailScreen({
    super.key,
    required this.accountId,
    required this.workspaceId,
  });
  final String accountId, workspaceId;

  @override
  Color pageTint(BuildContext context) => accountTintById(context, accountId);

  @override
  ConsumerState<AccountDetailScreen> createState() =>
      _AccountDetailScreenState();
}

class _AccountDetailScreenState extends ConsumerState<AccountDetailScreen> {
  AccountRecordRange _range = AccountRecordRange.all;

  Future<void> _showBalanceAdjustModal(
    BuildContext context,
    AppController app,
    LedgerAccount account,
    int currentPaise,
  ) async {
    final choice = await showSnappyDialog<({BalanceAdjustmentMode? mode})>(
      context: context,
      builder: (c) => AlertDialog(
        scrollable: true,
        title: const Text('Adjust balance'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (app.canCheckBalance(account)) ...[
              _AdjustOption(
                title: account.icon == 'cash' ? 'Count cash' : 'Check balance',
                subtitle: 'Compare what you have with the balance here.',
                onTap: () => Navigator.pop(c, (mode: null)),
              ),
              const SizedBox(height: K.s3),
            ],
            _AdjustOption(
              title: 'Record balance adjustment',
              subtitle: 'Add a dated entry for the difference. It won’t count as income or spending.',
              onTap: () =>
                  Navigator.pop(c, (mode: BalanceAdjustmentMode.record)),
            ),
            const SizedBox(height: 10),
            _AdjustOption(
              title: 'Change opening balance',
              subtitle: 'Correct the starting balance. Existing entries stay unchanged and no new entry is added.',
              onTap: () =>
                  Navigator.pop(c, (mode: BalanceAdjustmentMode.opening)),
            ),
          ],
        ),
        actions: [
          DialogActions(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(c),
                child: const Text('Cancel'),
              ),
            ],
          ),
        ],
      ),
    );
    if (choice == null || !context.mounted) return;
    final mode = choice.mode;
    final recording = mode == BalanceAdjustmentMode.record;
    final checking = mode == null;
    final checkTitle = account.icon == 'cash' ? 'Count cash' : 'Check balance';
    var input = '';
    final owes = account.kind == AccountKind.liability;
    var negative = currentPaise < 0 || (owes && currentPaise == 0);
    String? conflict;
    final formKey = GlobalKey<FormState>();
    final applied = await showSnappyDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setState) {
          final parsed = parseRupees(input, allowZero: true);
          final target = parsed == null ? null : (negative ? -parsed : parsed);
          final delta = target == null ? null : target - currentPaise;
          String exact(int amount) => money(amount, showPaise: true);
          return AlertDialog(
            scrollable: true,
            title: Text(
              checking
                  ? checkTitle
                  : recording
                  ? 'Record balance adjustment'
                  : 'Change opening balance',
            ),
            content: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Current balance: ${exact(currentPaise)}'),
                  const SizedBox(height: 12),
                  SegmentedButton<bool>(
                    direction:
                        MediaQuery.sizeOf(c).width - 84 <
                            MediaQuery.textScalerOf(c).scale(13) * 20
                        ? Axis.vertical
                        : Axis.horizontal,
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(owes ? 'In credit (+)' : 'Positive (+)'),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(owes ? 'Owed (−)' : 'Negative (−)'),
                      ),
                    ],
                    selected: {negative},
                    onSelectionChanged: (selection) =>
                        setState(() => negative = selection.first),
                  ),
                  const SizedBox(height: 12),
                  AmountField(
                    initialValue: input,
                    selectAllOnFocus: true,
                    textInputAction: TextInputAction.done,
                    labelText: checking
                        ? 'Actual balance'
                        : 'New current balance',
                    onChanged: (value) => setState(() => input = value),
                    validator: (_) => target == null
                        ? 'Enter a rupee amount with up to two decimal places'
                        : null,
                  ),
                  const SizedBox(height: 12),
                  if (checking) ...[
                    if (delta == null)
                      const Text('Enter what you have today.')
                    else if (delta == 0)
                      const Text('The balances match.')
                    else ...[
                      Text(
                        '${exact(delta.abs())} ${delta < 0 ? 'less' : 'more'} than recorded',
                      ),
                      const Text(
                        'Keep this difference open. No record is added.',
                      ),
                    ],
                  ] else if (input.trim().isEmpty)
                    const Text('Enter a different balance to save.')
                  else if (delta == 0)
                    const Text('The balance is unchanged.')
                  else if (delta != null) ...[
                    Text('New current balance: ${exact(target!)}'),
                    if (recording) ...[
                      Text(
                        'Entry today: ${money(delta, showPaise: true, signed: true)}',
                      ),
                      const Text('Income and spending stay unchanged.'),
                    ] else ...[
                      Text(
                        'Opening balance: ${exact(account.openingPaise)} → '
                        '${exact(account.openingPaise + delta)}',
                      ),
                      const Text('No new entry. Past balances will shift.'),
                    ],
                  ],
                  if (conflict != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      conflict!,
                      style: TextStyle(color: Theme.of(c).colorScheme.error),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              DialogActions(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(c),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed:
                        input.trim().isEmpty ||
                            (!checking && delta == 0) ||
                            conflict != null
                        ? null
                        : () {
                            if (!formKey.currentState!.validate()) return;
                            try {
                              final changed = mode == null
                                  ? app.saveBalanceCheck(
                                      account,
                                      expectedBalance: currentPaise,
                                      targetPaise: target!,
                                    )
                                  : app.reconcileAccountBalance(
                                      account,
                                      expectedBalance: currentPaise,
                                      targetPaise: target!,
                                      mode: mode,
                                    );
                              Navigator.pop(c, changed);
                            } on StateError catch (error) {
                              setState(() => conflict = error.message);
                            }
                          },
                    child: Text(
                      checking
                          ? (delta == 0
                                ? 'Confirm balance'
                                : 'Keep difference open')
                          : recording
                          ? 'Record adjustment'
                          : 'Update opening balance',
                    ),
                  ),
                ],
              ),
            ],
          );
        },
      ),
    );
    if (applied == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            checking
                ? 'Balance check saved.'
                : recording
                ? 'Balance adjustment recorded.'
                : 'Opening balance updated.',
          ),
        ),
      );
    }
  }

  Future<void> _editAccountDetails(
    BuildContext context,
    LedgerAccount account,
  ) async {
    final deleted = await Navigator.of(context).push<bool>(
      SnappyPageRoute(
        tint: PageTint.read(context),
        builder: (_) => EditAccountScreen(account: account),
      ),
    );
    if (deleted == true && context.mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final accounts = widget.workspaceId == 'together' && !app.linked
        ? const <LedgerAccount>[]
        : app.ledger.accountsFor(widget.workspaceId);
    final account = accounts.where((a) => a.id == widget.accountId).firstOrNull;
    if (account == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Account Detail')),
        body: const Center(child: Text('Account not found.')),
      );
    }
    if (widget.workspaceId == 'me' &&
        app.goldLoans.any((l) => l.id == account.id)) {
      return GoldPledgeScreen(account.id);
    }
    final index = accounts.indexOf(account);
    final transactions = app.ledger.transactionsFor(widget.workspaceId);
    final color = accountTileColor(account, index);
    final txs =
        transactions
            .where((t) => t.postings.any((p) => p.accountId == account.id))
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    final balance = accountBalance(account, transactions);
    final now = DateTime.now();
    final shown = txs.where((t) => _range.includes(t.date, now)).toList();
    int movement(LedgerTransaction transaction) => transaction.postings
        .where((p) => p.accountId == account.id)
        .fold<int>(0, (sum, p) => sum + p.amountPaise);
    final netMovement = shown.fold<int>(0, (sum, t) => sum + movement(t));
    final card = account.kind == AccountKind.liability && account.icon == 'card'
        ? account.cardDetails ?? const CardDetails()
        : null;
    final nextDay = DateTime(now.year, now.month, now.day + 1);
    final hasFutureRecords = txs.any((t) => !t.date.isBefore(nextDay));
    // What the account holds today. Records dated later count on their date.
    final todayBalance = accountBalanceOn(account, txs, now);
    final lastPayment = card == null
        ? null
        : latestCardPayment(
            account,
            accounts,
            txs,
            asOf: nextDay.subtract(const Duration(microseconds: 1)),
          );
    final available = card?.availablePaise(todayBalance);
    final limit = card?.limitPaise;
    final availableFirst =
        card?.showAvailableFirst == true && available != null;
    final owedLoan = card == null && account.kind == AccountKind.liability;
    final mainLabel = owedLoan
        ? 'Amount owed'
        : card == null
        ? 'Current balance'
        : availableFirst
        ? 'Available credit (est.)'
        : 'Amount owed';
    final mainPaise = owedLoan
        ? -todayBalance
        : card == null
        ? todayBalance
        : availableFirst
        ? available
        : card.owedPaise(todayBalance);
    final monthStart = AccountRecordRange.month.startDate(now);
    final monthStartBalance = accountBalance(
      account,
      txs.where((t) => t.date.isBefore(monthStart)),
    );
    final monthMovement = txs
        .where((t) => AccountRecordRange.month.includes(t.date, now))
        .fold<int>(0, (sum, t) => sum + movement(t));
    final monthPercent = monthStartBalance == 0
        ? null
        : (monthMovement / monthStartBalance.abs()) * 100;
    // A change under one percent reads better as an amount.
    final movementLabel = monthPercent == null || monthPercent.abs() < .5
        ? money(monthMovement, showPaise: true, signed: true)
        : '${monthPercent > 0 ? '+' : '−'}${monthPercent.abs().toStringAsFixed(0)}%';

    final investment = app.isInvestmentHolding(account);
    final bankDetails =
        !investment &&
            account.kind == AccountKind.asset &&
            account.icon == 'bank'
        ? account.bankDetails
        : null;
    final product = account.investmentProduct;
    final kindLabel = card != null
        ? cardMetaSubtitle(card) ?? accountTypeLabel(account)
        : product?.label ??
              account.termDepositType?.label ??
              [
                ?bankDetails?.bankName,
                ?bankDetails?.accountType,
              ].join(' · ').ifEmpty(accountTypeLabel(account));
    final showKind =
        kindLabel.trim().toLowerCase() != account.name.trim().toLowerCase();
    String hidden(String text) => app.showBalance ? text : K.masked;

    InvestmentWorth worthOn(List<DateTime> days) => investmentWorths(
      accounts: [account],
      transactions: txs,
      items: app.itemsFor(widget.workspaceId),
      days: days,
      today: now,
    ).single;
    final worth = investment ? worthOn([now]) : null;

    final catalogue =
        ref.watch(cardCatalogueProvider).value ?? CardCatalogue.empty;
    final cardDue = card == null
        ? null
        : app
              .cardDuesOn(DateTime.now())
              .where((d) => d.card.id == account.id)
              .firstOrNull;
    final cardBadge = AccountBadge(
      account,
      size: 52,
      radius: 15,
      color: Color.lerp(color, Colors.white, .2),
    );
    final cardArt = card != null
        ? catalogue.match(
            name: account.name,
            bank: bankNameForAccount(account),
            coBrand: card.coBrand,
            catalogueCard: card.catalogueCard,
          )
        : null;

    void add(EntryKind kind, {String? to}) => openEntryForm(
      context,
      kind,
      accountId: to == null ? account.id : null,
      toAccountId: to,
    );
    final canPlan =
        !app.together &&
        widget.workspaceId == 'me' &&
        !account.archived &&
        investment &&
        !app.isMatured(account);
    final active = !account.archived && !app.together;
    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            cardArt?.artworkUrl != null
                ? CardArtwork(
                    cardArt!,
                    width: 78,
                    radius: 7,
                    fallback: cardBadge,
                  )
                : cardBadge,
            const SizedBox(width: K.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    account.name,
                    style: K.h2.copyWith(color: K.onTint),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (showKind) Text(kindLabel, style: K.headerNote),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: K.s4),
        HeaderFigure(
          label: mainLabel,
          figure: app.showBalance
              ? AnimatedMoney(
                  mainPaise,
                  format: (p) => money(p, showPaise: true),
                  style: K.heroAmount,
                  fit: false,
                )
              : Text(K.masked, style: K.heroAmount),
          note: cardDue == null
              ? (!app.showBalance
                    ? null
                    : monthMovement == 0
                    ? 'No change in the last 30 days'
                    : '$movementLabel in the last 30 days')
              : 'Payment due ${fullDate(cardDue.date)}',
        ),
        const SizedBox(height: K.s4),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (canPlan)
              HeaderAction(
                icon: Icons.event_repeat_rounded,
                label: 'Plan payment',
                onTap: () => pushPage(
                  context,
                  PlanEditor(PlanType.bill, fundingAccount: account),
                ),
              )
            else if (!investment && active)
              account.kind == AccountKind.liability
                  ? HeaderAction(
                      icon: Icons.payments_outlined,
                      label: 'Repay',
                      onTap: () => repayCard(context, app, account),
                    )
                  : HeaderAction(
                      icon: Icons.swap_horiz_rounded,
                      label: 'Transfer',
                      onTap: () => add(EntryKind.transfer),
                    ),
            if (!investment)
              HeaderAction(
                icon: Icons.tune_rounded,
                label: 'Adjust',
                tooltip: 'Adjust balance',
                onTap: () => _showBalanceAdjustModal(
                  context,
                  app,
                  account,
                  todayBalance,
                ),
              ),
            if (bankDetails != null)
              HeaderAction(
                icon: Icons.ios_share_rounded,
                label: 'Copy details',
                tooltip: 'Copy details to share',
                onTap: () =>
                    _copyText(context, bankDetails.shareText(), 'Bank details'),
              ),
            HeaderAction(
              icon: Icons.edit_rounded,
              label: 'Edit',
              tooltip: 'Edit account',
              onTap: () => _editAccountDetails(context, account),
            ),
          ],
        ),
      ],
    );

    final cardRows = [
      if (card != null) ...[
        if (available != null)
          availableFirst
              ? DetailRow(
                  'Amount owed',
                  hidden(money(card.owedPaise(todayBalance), showPaise: true)),
                )
              : DetailRow(
                  'Available credit (est.)',
                  hidden(money(available, showPaise: true)),
                ),
        if (limit != null) DetailRow('Credit limit', hidden(money(limit))),
        if (app.showBalance && todayBalance > 0)
          DetailRow('Credit on card', money(todayBalance, showPaise: true)),
        if (card.billingDay case final day?)
          DetailRow('Billing cycle day', '$day'),
        if (cardDue != null) ...[
          DetailRow('Payment due', fullDate(cardDue.date)),
          if (cardDue.amount > 0)
            DetailRow(
              cardDue.billed ? 'Bill to pay (est.)' : 'Owed so far',
              hidden(money(cardDue.amount, showPaise: true)),
            ),
        ],
        if (lastPayment case final payment?) ...[
          DetailRow('Last bill paid', fullDate(payment.date.toLocal())),
          DetailRow(
            'Last bill paid amount',
            hidden(money(payment.amountPaise, showPaise: true)),
          ),
        ],
      ],
      if (app.goldHolding(account) case final gold?)
        DetailRow(
          'Weight',
          hidden('${goldWeight(gold.weightMg)} · ${gold.purity.label}'),
        ),
      if (worth != null && worth.used) ...[
        DetailRow('Money put in', hidden(money(worth.invested))),
        DetailRow(
          worth.growth < 0 ? 'Loss' : 'Growth',
          hidden(
            [
              money(worth.growth, signed: worth.growth != 0),
              if (worth.percent case final percent? when percent != 0)
                '(${percent.abs()}%)',
            ].join(' '),
          ),
        ),
      ],
      if (product != null) ...[
        if (account.bankDetails?.investmentDescription case final description?)
          DetailRow(product.descriptionLabel, description),
        if (account.bankDetails?.investmentReference case final reference?)
          DetailRow(product.referenceLabel, reference),
      ],
    ];
    final cardNotes = [
      if (card != null && available == null)
        'Add a credit limit to see available credit.',
      if (card != null && lastPayment == null)
        'No bank-to-card payments recorded yet.',
      if (app.showBalance && hasFutureRecords)
        'Figures are through today. With future-dated records: '
            '${money(balance, showPaise: true)}.',
    ];

    final emptyAccount = EmptyState(
      icon: Icons.receipt_long_outlined,
      title: 'No records yet',
      message: investment
          ? 'Confirmed funding and other investment records will appear here.'
          : 'Records you add to ${account.name} appear here, with its balance '
                'history.',
      actionLabel: investment ? null : 'Add record',
      onAction: investment ? null : () => add(EntryKind.expense),
    );

    return Scaffold(
      appBar: AppBar(title: Semantics(header: true, label: account.name)),
      bottomNavigationBar: investment || account.archived || txs.isEmpty
          ? null
          : ThumbBar(
              tools: const [],
              add: AddAction(
                label: 'Record',
                onPressed: () => add(
                  account.kind == AccountKind.liability && card == null
                      ? EntryKind.transfer
                      : EntryKind.expense,
                  to: account.kind == AccountKind.liability && card == null
                      ? account.id
                      : null,
                ),
              ),
            ),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(child: HeaderBlock(child: header)),
          SliverPadding(
            padding: EdgeInsets.fromLTRB(
              K.pad,
              K.s2,
              K.pad,
              shown.isEmpty ? 40 : 0,
            ),
            sliver: SliverList.list(
              children: [
                if (card != null &&
                    limit != null &&
                    limit > 0 &&
                    app.showBalance)
                  _CreditUsage(
                    owed: card.owedPaise(todayBalance),
                    limit: limit,
                  ),
                ...divided(cardRows),
                if (!account.archived &&
                    app.goldHolding(account) != null &&
                    ref.watch(goldPricesProvider) != null) ...[
                  const SizedBox(height: K.s2),
                  GoldUpkeep(
                    physical:
                        account.goldInvestmentType !=
                        GoldInvestmentType.digital,
                  ),
                  if (app.goldWeightOutdated(account))
                    const Notice(
                      'Money moved here since the weight was saved. Update the weight to keep the value right.',
                      icon: Icons.scale_outlined,
                    ),
                ],
                if (app.showBalance &&
                    card != null &&
                    card.isLowAvailable(todayBalance))
                  const Notice(
                    'Low available credit',
                    icon: Icons.warning_amber_rounded,
                  ),
                for (final note in cardNotes)
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: K.rowPad,
                      vertical: K.s2,
                    ),
                    child: Text(note, style: K.small),
                  ),
                if (card != null)
                  _AccountPlans(
                    app: app,
                    account: account,
                    workspaceId: widget.workspaceId,
                  ),
                if (bankDetails != null) ...[
                  _BankDetailsCard(details: bankDetails),
                  const SizedBox(height: K.s3),
                ] else if (!investment &&
                    account.kind == AccountKind.asset &&
                    account.icon == 'bank') ...[
                  Align(
                    alignment: Alignment.centerLeft,
                    child: TextButton.icon(
                      onPressed: () => _editAccountDetails(context, account),
                      icon: const Icon(Icons.add, size: 18),
                      label: const Text('Add bank details'),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],
                if (widget.workspaceId == 'me' &&
                    account.icon == 'jewellery') ...[
                  JewelleryAdvanceCard(account: account),
                  const SizedBox(height: K.s3),
                ],
                if (widget.workspaceId == 'me' &&
                    (account.termDepositType != null ||
                        app.accountMaturity(account) != null)) ...[
                  DepositMaturityCard(
                    account: account,
                    onEdit: () => _editAccountDetails(context, account),
                  ),
                  const SizedBox(height: K.s3),
                ],
                if (widget.workspaceId == 'me' &&
                    account.termDepositType == TermDepositType.recurring) ...[
                  RdProgressCard(account: account),
                  const SizedBox(height: K.s3),
                ],
                if (!app.together &&
                    widget.workspaceId == 'me' &&
                    !account.archived &&
                    (!app.isMatured(account) ||
                        app.fundedFixedDepositPrincipal(account) > 0) &&
                    investment) ...[
                  InvestmentPaymentsCard(account: account),
                  const SizedBox(height: K.s3),
                ],
                if (investment)
                  _AccountPlans(
                    app: app,
                    account: account,
                    workspaceId: widget.workspaceId,
                  ),
                if (txs.isEmpty)
                  emptyAccount
                else ...[
                  const SectionTitle('Balance history'),
                  if (!app.showBalance)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
                      child: Text('Balances are hidden.', style: K.small),
                    )
                  else if (shown.isNotEmpty)
                    Builder(
                      builder: (context) {
                        final first = shown.last.date.toLocal();
                        final start = _range == AccountRecordRange.all
                            ? DateTime(first.year, first.month, first.day)
                            : _range.startDate(now);
                        final last = shown.first.date.toLocal();
                        final endDay = last.isAfter(now) ? last : now;
                        final end = DateTime(
                          endDay.year,
                          endDay.month,
                          endDay.day + 1,
                        );
                        var runningBalance = accountBalance(
                          account,
                          txs.where((t) => t.date.isBefore(start)),
                        );
                        final points = [(start, runningBalance)];
                        for (final transaction in shown.reversed) {
                          runningBalance += movement(transaction);
                          points.add((transaction.date, runningBalance));
                        }
                        points.add((end, runningBalance));
                        // Against the owner's own money in it, a gap is growth.
                        final own = !investment
                            ? null
                            : worthOn([
                                DateTime(
                                  start.year,
                                  start.month,
                                  start.day - 1,
                                ),
                                for (final (date, _) in points.skip(1)) date,
                              ]).putIn;
                        return _BalanceHistory(
                          points: points,
                          putIn: own == null
                              ? null
                              : [
                                  for (final (i, (date, _)) in points.indexed)
                                    (date, own[i]),
                                ],
                        );
                      },
                    ),
                  const SizedBox(height: K.s2),
                  PillChoices(
                    options: [
                      for (final range in AccountRecordRange.values)
                        range.label,
                    ],
                    selected: _range.label,
                    onSelected: (value) => setState(() {
                      _range = AccountRecordRange.values.firstWhere(
                        (range) => range.label == value,
                      );
                    }),
                  ),
                  const SizedBox(height: K.s3),
                  SectionTitle(
                    'Records',
                    note: shown.length == 1
                        ? '1 record'
                        : '${shown.length} records',
                  ),
                  if (shown.isNotEmpty && app.showBalance)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(
                        K.rowPad,
                        0,
                        K.rowPad,
                        K.s1,
                      ),
                      child: Text(
                        'Net account movement: ${money(netMovement, showPaise: true, signed: true)}',
                        style: K.small,
                      ),
                    ),
                  if (shown.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(K.rowPad),
                      child: Text(
                        'No records in this date range.',
                        style: K.body,
                      ),
                    ),
                ],
              ],
            ),
          ),
          if (shown.isNotEmpty)
            SliverPadding(
              padding: const EdgeInsets.fromLTRB(K.pad, 0, K.pad, 40),
              sliver: SliverList.builder(
                itemCount: shown.length,
                itemBuilder: (_, i) => TxRow(shown[i]),
              ),
            ),
        ],
      ),
    );
  }
}

extension on String {
  String ifEmpty(String fallback) => isEmpty ? fallback : this;
}
