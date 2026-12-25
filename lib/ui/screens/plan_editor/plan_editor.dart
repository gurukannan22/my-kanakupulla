import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../explore/app_features.dart';
import '../../../domain/gold_investment.dart';
import '../../../domain/investment_funding.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart' show parseRupees;
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../../domain/term_deposit.dart';
import '../../common/category_picker.dart';
import '../../common/spent_for_picker.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/calendar_date_field.dart';
import '../../common/form_page.dart';
import '../../common/confirm_removal.dart';
import '../../common/app_services.dart';
import '../add_account/add_account_screen.dart';
import '../planner/plan_card.dart' show reminderChoices, reminderLabel;
import '../planner/record_planned_payment_button.dart' show refreshReminder;
import '../planner/plan_presentation.dart';
import 'payment_schedule_fields.dart';
import '../../common/amount_field.dart';
import '../../common/sheet_select_field.dart';
import '../../common/page_tint.dart';
import '../../common/press_scale.dart';
import '../../theme.dart';

class PlanEditor extends ConsumerStatefulWidget implements TintedPage {
  const PlanEditor(
    this.type, {
    super.key,
    this.existing,
    this.fundingAccount,
    this.initialGoalId,
  });
  final PlanType type;
  final PlannerItem? existing;

  /// The account this is for: the one to fund, the card of a statement or the
  /// investment of a valuation.
  final LedgerAccount? fundingAccount;
  final String? initialGoalId;
  @override
  Color pageTint(BuildContext context) => featureFor(type).color;

  @override
  ConsumerState<PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends ConsumerState<PlanEditor> {
  static const _receiptUnavailable =
      'Receipt image unavailable. You can attach it again.';
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(
    text: widget.existing?.title ?? widget.fundingAccount?.name,
  );
  String decimal(int? n) =>
      n == null ? '' : '${n ~/ 100}.${(n % 100).toString().padLeft(2, '0')}';
  late final amount = TextEditingController(
    text:
        widget.existing?.payment.variableAmount == true &&
            widget.existing?.amount == 0
        ? ''
        : decimal(widget.existing?.amount),
  );
  late final basis = TextEditingController(
    text: decimal(widget.existing?.basis),
  );
  late final note = TextEditingController(text: widget.existing?.note);
  late DateTime date = widget.existing?.date ?? DateTime.now();
  late bool autoPost = widget.existing?.autoPost ?? false;
  late int? remind = widget.existing?.payment.remindDays;
  late int interval = widget.existing?.interval ?? (preset.monthly ? 1 : 0);
  late PaymentPreset preset =
      widget.existing?.payment.preset ??
      investmentFundingPreset(
        widget.fundingAccount?.icon ?? '',
        product: widget.fundingAccount?.investmentProduct,
      ) ??
      PaymentPreset.custom;
  late final days = TextEditingController(
    text: widget.existing?.payment.everyDays.toString(),
  );
  late final count = TextEditingController(
    text: widget.existing?.payment.paymentsLeft?.toString(),
  );
  late DateTime? ends = widget.existing?.payment.endDate;
  late bool variable = widget.existing?.payment.variableAmount ?? false;
  late bool daily = (widget.existing?.payment.everyDays ?? 0) > 0;
  late String? _spentFor = widget.existing?.spentFor;
  String? account, record;
  late String destinationAccount =
      widget.existing?.destinationAccount ?? widget.fundingAccount?.id ?? '';
  late bool transfer =
      widget.existing?.isTransfer ??
      (widget.type == PlanType.bill && widget.fundingAccount != null);
  String? goalId;
  bool goalInitialized = false;
  late String linkedListId = widget.existing?.linkedListId ?? '';
  String? _photo;
  Uint8List? _photoBytes;
  DateTime? cycle;

  void _setPhoto(String? encoded) {
    _photo = encoded;
    _photoBytes = null;
    if (encoded == null) return;
    try {
      _photoBytes = base64Decode(encoded);
    } on FormatException {
      // An old attachment should not prevent editing its transaction notes.
    }
  }

  bool processing = false;
  @override
  void initState() {
    super.initState();
    _setPhoto(widget.existing?.attachment);
    record = widget.existing?.recordId;
    cycle = widget.existing?.cycleStart;
    account =
        widget.existing?.account ??
        (widget.type == PlanType.investment ? widget.fundingAccount?.id : null);
  }

  @override
  void dispose() {
    for (final c in [title, amount, basis, note, days, count]) {
      c.dispose();
    }
    super.dispose();
  }

  void _usePreset(PaymentPreset value) {
    setState(() {
      final previous = preset;
      if (title.text.trim().isEmpty || title.text == previous.label) {
        title.text = value == PaymentPreset.custom ? '' : value.label;
      }
      if (note.text.trim().isEmpty || note.text == previous.category) {
        note.text = value.category ?? '';
      }
      if (previous != value) {
        destinationAccount = '';
        goalId = null;
      }
      preset = value;
      transfer = value.transfer;
      if (value == PaymentPreset.custom) return;
      interval = value.monthly
          ? 1
          : (value == PaymentPreset.insurance ? 12 : 0);
      daily = false;
      variable = value.variable;
      autoPost = false;
    });
  }

  /// A deposit is paid once and a refill has no fixed date or price, so the
  /// owner confirms those.
  bool get _canAutoRecord =>
      preset != PaymentPreset.fd && widget.existing?.payment.stock == null;

  Future<void> scan() async {
    setState(() => processing = true);
    try {
      final receipt = await ref.read(deviceServicesProvider)?.scanReceipt();
      if (!mounted || receipt == null) return;
      setState(() {
        _photo = base64Encode(receipt.bytes);
        _photoBytes = receipt.bytes;
        final existingNote = note.text.trim();
        note.text = existingNote.isEmpty
            ? receipt.text
            : '$existingNote\n${receipt.text}';
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not read this image. Enter the details manually.',
            ),
          ),
        );
      }
    } finally {
      if (mounted) setState(() => processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final device = ref.watch(deviceServicesProvider);
    final app = ref.watch(bookStateProvider).controller, type = widget.type;
    if (!goalInitialized) {
      goalId =
          widget.initialGoalId ??
          (widget.existing == null ? null : app.goalForPlan(widget.existing!));
      if (widget.initialGoalId != null) autoPost = false;
      goalInitialized = true;
    }
    final payment = type == PlanType.bill || type == PlanType.template;
    final hasDate = [
      PlanType.bill,
      PlanType.card,
      PlanType.loan,
      PlanType.investment,
      PlanType.warranty,
      PlanType.receipt,
    ].contains(type);
    final canRemind = const [
      PlanType.bill,
      PlanType.card,
      PlanType.loan,
      PlanType.warranty,
    ].contains(type);
    final hasAmount =
        type != PlanType.rule &&
        type != PlanType.warranty &&
        type != PlanType.shopping;
    final hasBasis = type == PlanType.investment || type == PlanType.loan;
    final requestedTarget = transfer
        ? app.activeAccounts
              .where((a) => a.id == destinationAccount)
              .firstOrNull
        : null;
    final requiresBank =
        preset == PaymentPreset.fd ||
        preset == PaymentPreset.rd ||
        requestedTarget?.termDepositType != null;
    final depositBank = requestedTarget?.bankDetails?.bankName;
    final sources = payment
        ? app.activeAccounts.where(
            (a) =>
                acceptsPaymentSource(a, preset, destination: requestedTarget),
          )
        : app.activeAccounts;
    final selected = account == null || account!.isEmpty
        ? sources.firstOrNull
        : sources.where((a) => a.id == account).firstOrNull;
    final destinations = app.activeAccounts.where((a) {
      if (a.id == selected?.id) return false;
      return switch (preset) {
        PaymentPreset.jewellery =>
          a.goldInvestmentType == GoldInvestmentType.offlinePlan,
        PaymentPreset.creditCardEmi =>
          a.kind == AccountKind.liability && a.icon == 'card',
        PaymentPreset.rd || PaymentPreset.fd =>
          a.kind == AccountKind.asset &&
              (a.termDepositType ==
                      (preset == PaymentPreset.rd
                          ? TermDepositType.recurring
                          : TermDepositType.fixed) ||
                  (widget.existing?.payment.preset == preset &&
                      widget.existing?.destinationAccount == a.id) ||
                  (a.termDepositType == null &&
                      app.accountMaturity(a) != null)),
        PaymentPreset.digitalGold =>
          a.goldInvestmentType == GoldInvestmentType.digital ||
              (a.isGoldInvestment && a.goldInvestmentType == null) ||
              (widget.existing?.payment.preset == preset &&
                  widget.existing?.destinationAccount == a.id),
        PaymentPreset.goldEtf => a.goldInvestmentType == GoldInvestmentType.etf,
        PaymentPreset.investment => a.isInvestmentAccount,
        PaymentPreset.sip || PaymentPreset.refundableDeposit =>
          a.kind == AccountKind.asset && a.icon != 'jewellery',
        _ => true,
      };
    });
    final target = destinations
        .where((a) => a.id == destinationAccount)
        .firstOrNull;
    final once =
        preset == PaymentPreset.fd ||
        target?.termDepositType == TermDepositType.fixed;
    final repeats = !once && (daily || interval > 0);
    final canLinkGoal =
        transfer &&
        !app.together &&
        selected?.kind == AccountKind.asset &&
        target?.kind == AccountKind.asset;
    final availableGoals = app.goals.where(
      (g) =>
          (g.active || g.id == goalId) &&
          (!g.isGold || target?.isGoldInvestment == true),
    );
    final linkedGoal = canLinkGoal && availableGoals.any((g) => g.id == goalId)
        ? goalId
        : null;
    final splitLists = type == PlanType.bill && !transfer
        ? app.allLists
              .where((l) => l.isSplit && !l.isArchived && !l.isLocked)
              .toList()
        : const [];
    final selectedSplitListId = splitLists.any((l) => l.id == linkedListId)
        ? linkedListId
        : '';
    void save() {
      if (!validateVisibleFields(form)) return;
      if (type == PlanType.bill &&
          repeats &&
          ends != null &&
          paymentDay(ends!).isBefore(paymentDay(date))) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('End the schedule on or after the due date.'),
          ),
        );
        return;
      }
      final maturity = target == null
          ? null
          : app.investmentPaymentEndDate(target);
      if (transfer &&
          maturity != null &&
          DateUtils.dateOnly(date).isAfter(maturity)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Choose a date on or before maturity.')),
        );
        return;
      }
      if (type == PlanType.investment &&
          account != null &&
          account!.isNotEmpty &&
          !app.activeAccounts.any((a) => a.id == account)) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Choose an active account or track separately.'),
          ),
        );
        return;
      }
      if (type == PlanType.investment &&
          DateUtils.dateOnly(date)
              .isAfter(DateUtils.dateOnly(DateTime.now()))) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Choose today or an earlier date.')),
        );
        return;
      }
      final old = widget.existing;
      final saved = PlannerItem(
        id:
            old?.id ??
            (type == PlanType.investment
                ? 'valuation-${DateTime.now().microsecondsSinceEpoch}'
                : DateTime.now().microsecondsSinceEpoch.toString()),
        workspace: app.workspace,
        type: type,
        title: title.text.trim(),
        amount: parseRupees(amount.text) ?? 0,
        basis: parseRupees(basis.text) ?? 0,
        date: hasDate ? date : null,
        note: note.text.trim(),
        interval: once ? 0 : interval,
        autoPost:
            !once &&
            _canAutoRecord &&
            linkedGoal == null &&
            !variable &&
            autoPost,
        payment: type != PlanType.bill
            ? PlannedPayment(remindDays: canRemind ? remind : null)
            : PlannedPayment(
                preset: preset,
                everyDays: !once && daily ? int.parse(days.text.trim()) : 0,
                paymentsLeft: repeats ? int.tryParse(count.text.trim()) : null,
                endDate: repeats ? ends : null,
                variableAmount: !once && variable,
                autoPay: old?.payment.autoPay ?? false,
                remindDays: remind,
                stock: old?.payment.stock,
                linkedListId: !transfer && selectedSplitListId.isNotEmpty
                    ? selectedSplitListId
                    : null,
              ),
        anchorDay: old?.date == date ? old!.anchorDay : date.day,
        account: type == PlanType.investment
            ? (account ?? '')
            : (selected?.id ?? ''),
        destinationAccount: transfer
            ? target!.id
            : type == PlanType.card
            ? destinationAccount
            : old?.repaymentCardId ?? '',
        done: old?.done ?? false,
        attachment: _photo,
        recordId: record,
        cycleStart: cycle,
        spentFor: payment && !transfer && !app.together ? _spentFor : null,
      );
      app.saveItem(
        saved,
        goalId: type == PlanType.bill ? linkedGoal ?? '' : null,
      );
      if (type == PlanType.bill && !once && autoPost) {
        app.recordDueBills(DateTime.now());
      }
      if (device != null) {
        final now = app.items.where((i) => i.id == saved.id).firstOrNull;
        refreshReminder(device, old ?? saved, now).ignore();
      }
      Navigator.pop(context);
    }

    Future<void> delete() async {
      if (await confirmRemoval(context) && context.mounted) {
        device?.cancelReminder(widget.existing!).catchError((_) {});
        app.removeItem(widget.existing!.id);
        Navigator.pop(context);
      }
    }

    return FormPage(
      formKey: form,
      title:
          '${widget.existing == null ? 'New' : 'Edit'} ${planItemNames[type]}',
      subtitle: null,
      saveLabel: 'Save',
      onSave: processing ? null : save,
      actions: [
        if (widget.existing != null)
          IconButton(
            tooltip: 'Delete entry',
            icon: const Icon(Icons.delete_outline_rounded),
            onPressed: delete,
          ),
      ],
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: K.s3,
          children: [
            if (type == PlanType.bill) ...[
              SheetSelectField<PaymentPreset>(
                value: preset,
                labelText: 'Payment preset',
                searchHintText: 'Search presets',
                options: [
                  for (final option in PaymentPreset.values)
                    // Refills need a stock count, which their own form asks for.
                    if (option == preset ||
                        trackerKindOf(option) != TrackerKind.refill &&
                            (!app.together || !option.transfer))
                      SheetSelectOption(value: option, label: option.label),
                ],
                onChanged: (value) => _usePreset(value ?? PaymentPreset.custom),
              ),
              if (preset == PaymentPreset.creditCardEmi)
                const Text(
                  'Use when the original card purchase is already in Records.',
                ),
              if (preset == PaymentPreset.jewellery)
                const Text(
                  'Build up a store advance here. Record the purchase when you redeem it.',
                ),
            ],
            TextFormField(
              controller: title,
              decoration: InputDecoration(
                labelText: type == PlanType.rule
                    ? 'When description contains'
                    : 'Name',
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Enter a name' : null,
            ),
            if (type == PlanType.receipt || type == PlanType.warranty)
              SheetSelectField<String>(
                value: app.transactions.any((t) => t.id == record)
                    ? record
                    : '',
                labelText: 'Related record',
                searchHintText: 'Search records',
                options: [
                  const SheetSelectOption(value: '', label: 'None'),
                  for (final t in app.transactions)
                    SheetSelectOption(
                      value: t.id,
                      label: '${t.title} · ${planAmount(t.amountPaise)}',
                    ),
                ],
                onChanged: (v) => setState(
                  () => record = (v == null || v.isEmpty) ? null : v,
                ),
              ),
            if (type == PlanType.card) ...[
              CalendarDateField(
                label: 'Statement cycle starts',
                value: cycle,
                initialDate: date,
                onSelected: (value) => setState(() => cycle = value),
                onClear: () => setState(() => cycle = null),
              ),
            ],
            if (hasAmount)
              AmountField(
                controller: amount,
                labelText: switch (type) {
                  PlanType.investment => 'Current value',
                  PlanType.loan => 'Outstanding principal',
                  PlanType.card => 'Statement balance',
                  PlanType.bill when once => 'Deposit principal',
                  PlanType.bill when variable => 'Estimated amount (optional)',
                  _ => 'Amount',
                },
                validator: (v) {
                  if (type == PlanType.bill &&
                      !once &&
                      variable &&
                      (v ?? '').trim().isEmpty) {
                    return null;
                  }
                  return parseRupees(v ?? '') == null
                      ? 'Enter a positive amount'
                      : null;
                },
              ),
            if (hasBasis)
              AmountField(
                controller: basis,
                labelText: type == PlanType.investment
                    ? 'Total contributed'
                    : 'Interest due',
                validator: (v) =>
                    v != null &&
                        v.isNotEmpty &&
                        double.tryParse(v) != 0 &&
                        parseRupees(v) == null
                    ? 'Enter a valid amount'
                    : null,
              ),
            if (type == PlanType.investment) ...[
              SheetSelectField<String>(
                value:
                    app.activeAccounts.any(
                      (a) => a.id == account && app.isInvestmentHolding(a),
                    )
                    ? account
                    : '',
                labelText: 'Investment account',
                options: [
                  const SheetSelectOption(value: '', label: 'Track separately'),
                  for (final a in app.activeAccounts.where(
                    app.isInvestmentHolding,
                  ))
                    SheetSelectOption(
                      value: a.id,
                      label: a.name,
                      searchText: a.bankDetails?.bankName,
                      child: AccountLabel(a),
                    ),
                ],
                onChanged: (v) => setState(() => account = v),
              ),
              TextButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Add investment account'),
                onPressed: () => openAddAccount(
                  context,
                  initialType: 'invest',
                  fromPlannedPayment: true,
                ),
              ),
            ],
            if (type == PlanType.card) ...[
              SheetSelectField<String>(
                value:
                    app
                        .repaymentDestinations(PlanType.card)
                        .any((a) => a.id == destinationAccount)
                    ? destinationAccount
                    : '',
                labelText: 'Credit card',
                options: [
                  const SheetSelectOption(value: '', label: 'Choose later'),
                  for (final a in app.repaymentDestinations(PlanType.card))
                    SheetSelectOption(
                      value: a.id,
                      label: a.name,
                      searchText:
                          a.bankDetails?.bankName ?? a.cardDetails?.coBrand,
                      child: AccountLabel(a),
                    ),
                ],
                onChanged: (v) => setState(() => destinationAccount = v ?? ''),
              ),
              TextButton.icon(
                icon: const Icon(Icons.add),
                label: const Text('Add credit card'),
                onPressed: () => openAddAccount(
                  context,
                  initialType: 'card',
                  fromPlannedPayment: true,
                ),
              ),
            ],
            if (type == PlanType.bill && !app.together && !preset.transfer)
              SheetSelectField<bool>(
                key: ValueKey(preset),
                value: transfer,
                labelText: 'Plan type',
                searchable: false,
                options: const [
                  SheetSelectOption(value: false, label: 'Expense'),
                  SheetSelectOption(value: true, label: 'Transfer'),
                ],
                onChanged: (value) => setState(() => transfer = value ?? false),
              ),
            if (payment)
              SheetSelectField<String>(
                key: ValueKey((
                  'source',
                  preset,
                  selected?.id,
                  requestedTarget?.id,
                )),
                value: selected?.id,
                labelText: transfer ? 'From account' : 'Payment account',
                options: [
                  for (final a in sources)
                    SheetSelectOption(
                      value: a.id,
                      label: a.name,
                      searchText:
                          a.bankDetails?.bankName ?? a.cardDetails?.coBrand,
                      child: AccountLabel(a),
                    ),
                ],
                onChanged: sources.isEmpty
                    ? null
                    : (v) => setState(() => account = v),
                hintText: sources.isEmpty
                    ? 'No eligible accounts'
                    : 'Choose an account',
                validator: (_) => selected == null
                    ? requiresBank
                          ? 'Choose a bank account for this deposit'
                          : 'Choose an active account'
                    : null,
              ),
            if (payment && sources.isEmpty)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  icon: const Icon(Icons.add),
                  label: Text(
                    depositBank != null && requiresBank
                        ? 'Add an account at $depositBank'
                        : requiresBank
                        ? 'Add a bank account'
                        : 'Add a payment account',
                  ),
                  onPressed: () =>
                      openAddAccount(context, fromPlannedPayment: true),
                ),
              ),
            if (transfer)
              SheetSelectField<String>(
                key: ValueKey(('target', selected?.id, preset, target?.id)),
                value: target?.id ?? '',
                labelText: preset == PaymentPreset.jewellery
                    ? 'Offline Gold Plan'
                    : 'To account',
                options: [
                  const SheetSelectOption(
                    value: '',
                    label: 'Choose destination',
                  ),
                  for (final a in destinations)
                    SheetSelectOption(
                      value: a.id,
                      label: a.name,
                      searchText:
                          a.bankDetails?.bankName ?? a.cardDetails?.coBrand,
                      child: AccountLabel(a),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => destinationAccount = value ?? ''),
                validator: (value) =>
                    target == null || target.id == selected?.id
                    ? 'Choose a different active account'
                    : null,
              ),
            if (transfer && preset.transfer && target == null)
              TextButton.icon(
                icon: const Icon(Icons.add),
                label: Text(
                  preset == PaymentPreset.jewellery
                      ? 'Add offline gold plan'
                      : 'Add destination account',
                ),
                onPressed: () => openAddAccount(
                  context,
                  fromPlannedPayment: true,
                  initialType: switch (preset) {
                    PaymentPreset.jewellery =>
                      GoldInvestmentType.offlinePlan.icon,
                    PaymentPreset.digitalGold =>
                      GoldInvestmentType.digital.icon,
                    PaymentPreset.goldEtf => GoldInvestmentType.etf.icon,
                    PaymentPreset.sip || PaymentPreset.investment => 'invest',
                    PaymentPreset.rd => TermDepositType.recurring.icon,
                    PaymentPreset.fd => TermDepositType.fixed.icon,
                    PaymentPreset.creditCardEmi => 'card',
                    _ => 'bank',
                  },
                ),
              ),
            if (canLinkGoal && availableGoals.isNotEmpty)
              SheetSelectField<String>(
                key: ValueKey(('goal', selected?.id, destinationAccount)),
                value: linkedGoal ?? '',
                labelText: 'Link to goal',
                options: [
                  const SheetSelectOption(value: '', label: 'None'),
                  for (final goal in availableGoals)
                    SheetSelectOption(value: goal.id, label: goal.title),
                ],
                onChanged: (value) => setState(() {
                  goalId = value;
                  if (value != null && value.isNotEmpty) autoPost = false;
                }),
              ),
            if (type == PlanType.bill && !transfer && splitLists.isNotEmpty)
              SheetSelectField<String>(
                value: selectedSplitListId,
                labelText: 'Link to split list (optional)',
                options: [
                  const SheetSelectOption(value: '', label: 'None'),
                  for (final l in splitLists)
                    SheetSelectOption(
                      value: l.id,
                      label:
                          '${l.name} (${l.isTogether ? 'Together' : 'Private'})',
                    ),
                ],
                onChanged: (value) =>
                    setState(() => linkedListId = value ?? ''),
              ),
            if (hasDate) ...[
              CalendarDateField(
                label: type == PlanType.warranty
                    ? 'Warranty expires'
                    : type == PlanType.investment
                    ? 'Valuation date'
                    : type == PlanType.bill
                    ? (once ? 'Funding date' : 'Due date')
                    : 'Date',
                value: date,
                lastDate: type == PlanType.investment ? DateTime.now() : null,
                onSelected: (value) => setState(() => date = value),
              ),
            ],
            if (type == PlanType.bill &&
                !once &&
                linkedGoal == null &&
                !variable &&
                _canAutoRecord)
              SwitchListTile(
                title: const Text('Record automatically when due'),
                subtitle: const Text(
                  'Added to your records on the due date, when you open the app. No money is moved.',
                ),
                value: autoPost,
                onChanged: (v) => setState(() => autoPost = v),
              ),
            if (type == PlanType.bill)
              PaymentScheduleFields(
                repeat: once ? 0 : (daily ? -1 : interval),
                once: once,
                days: days,
                count: count,
                ends: ends,
                due: date,
                variable: variable,
                finished: widget.existing?.done ?? false,
                onRepeat: (value) => setState(() {
                  daily = value == -1;
                  interval = daily ? 0 : value;
                  if (daily && (int.tryParse(days.text) ?? 0) == 0) {
                    days.text = '28';
                  }
                }),
                onEnds: (value) => setState(() => ends = value),
                onVariable: (value) => setState(() {
                  variable = value;
                  if (value) autoPost = false;
                }),
              ),
            if (canRemind)
              SheetSelectField<int>(
                value: remind ?? -1,
                labelText: 'Remind me',
                searchable: false,
                options: [
                  for (final MapEntry(key: label, value: days)
                      in reminderChoices.entries)
                    SheetSelectOption(value: days ?? -1, label: label),
                  if (!reminderChoices.containsValue(remind))
                    SheetSelectOption(
                      value: remind!,
                      label: reminderLabel(remind),
                    ),
                ],
                onChanged: (v) =>
                    setState(() => remind = v == null || v < 0 ? null : v),
              ),
            if (type == PlanType.receipt) ...[
              if (_photoBytes case final bytes?)
                Image.memory(
                  bytes,
                  height: 160,
                  cacheHeight: (160 * MediaQuery.devicePixelRatioOf(context))
                      .ceil(),
                  errorBuilder: (_, _, _) => const Text(_receiptUnavailable),
                )
              else if (_photo != null)
                const Text(_receiptUnavailable),
              OutlinedButton(
                onPressed: processing ? null : scan,
                child: Text(
                  processing
                      ? 'Reading image…'
                      : 'Attach receipt and read text',
                ),
              ),
            ],
            TextFormField(
              controller: note,
              maxLines: type == PlanType.receipt
                  ? 6
                  : type == PlanType.rule || (payment && !transfer)
                  ? 1
                  : 2,
              decoration: InputDecoration(
                labelText: type == PlanType.rule || (payment && !transfer)
                    ? 'Category'
                    : type == PlanType.receipt
                    ? 'Review receipt text'
                    : 'Notes',
                // On a tall field the label starts at the top, with the text.
                alignLabelWithHint:
                    type != PlanType.rule && !(payment && !transfer),
                suffixIcon: type == PlanType.rule || (payment && !transfer)
                    ? CategoryPickButton(
                        controller: note,
                        history: ref.read(bookControllerProvider).transactions,
                      )
                    : null,
              ),
              validator: (v) =>
                  type == PlanType.rule && (v ?? '').trim().isEmpty
                  ? 'Enter a category'
                  : null,
            ),
            if (payment && !transfer && !app.together) ...[
              const SizedBox(height: K.s3),
              PressInk(
                borderRadius: BorderRadius.circular(K.rMd),
                onTap: () async {
                  FocusScope.of(context).unfocus();
                  final picked = await pickSpentFor(
                    context,
                    app,
                    current: _spentFor,
                    allowUnset: true,
                  );
                  if (picked != null && mounted) {
                    setState(() => _spentFor = picked.value);
                  }
                },
                child: InputDecorator(
                  decoration: InputDecoration(
                    labelText: 'For',
                    suffixIcon: Icon(
                      Icons.keyboard_arrow_down_rounded,
                      color: K.muted,
                    ),
                  ),
                  child: Text(
                    spentForLabel(_spentFor),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }
}
