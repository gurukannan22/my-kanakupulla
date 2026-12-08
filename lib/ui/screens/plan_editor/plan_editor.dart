import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/gold_investment.dart';
import '../../../domain/investment_funding.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart' show parseRupees;
import '../../../domain/planner.dart';
import '../../../domain/term_deposit.dart';
import '../../../domain/planned_payment.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/calendar_date_field.dart';
import '../../common/form_page.dart';
import '../../common/confirm_removal.dart';
import '../../common/app_services.dart';
import '../add_account/add_account_screen.dart';
import '../planner/plan_presentation.dart';
import 'payment_schedule_fields.dart';

class PlanEditor extends ConsumerStatefulWidget {
  const PlanEditor(
    this.type, {
    super.key,
    this.existing,
    this.fundingAccount,
    this.initialGoalId,
  });
  final PlanType type;
  final PlannerItem? existing;
  final LedgerAccount? fundingAccount;
  final String? initialGoalId;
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
  late int interval = widget.existing?.interval ?? (preset.monthly ? 1 : 0);
  late PaymentPreset preset =
      widget.existing?.payment.preset ??
      investmentFundingPreset(widget.fundingAccount?.icon ?? '') ??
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
  String? account, record;
  late String destinationAccount =
      widget.existing?.destinationAccount ?? widget.fundingAccount?.id ?? '';
  late bool transfer =
      widget.existing?.isTransfer ?? (widget.fundingAccount != null);
  String? goalId;
  bool goalInitialized = false;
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
    account = widget.existing?.account;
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
    final hasAmount =
        type != PlanType.rule &&
        type != PlanType.warranty &&
        type != PlanType.shopping;
    final hasBasis = type == PlanType.investment || type == PlanType.loan;
    final sources = app.activeAccounts.where(
      (a) =>
          (!preset.transfer && widget.fundingAccount == null) ||
          (a.kind == AccountKind.asset && a.icon != 'jewellery'),
    );
    final selected = account == null || account!.isEmpty
        ? sources.where((a) => a.id != destinationAccount).firstOrNull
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
    return Scaffold(
      appBar: AppBar(title: Text(planLabels[type]!)),
      body: Form(
        key: form,
        child: SingleChildScrollView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              if (type == PlanType.bill) ...[
                DropdownButtonFormField<PaymentPreset>(
                  isExpanded: true,
                  initialValue: preset,
                  menuMaxHeight: 400,
                  decoration: const InputDecoration(
                    labelText: 'Payment preset',
                  ),
                  items: [
                    for (final option in PaymentPreset.values)
                      if (!app.together || !option.transfer)
                        DropdownMenuItem(
                          value: option,
                          child: Text(option.label),
                        ),
                  ],
                  onChanged: (value) =>
                      _usePreset(value ?? PaymentPreset.custom),
                ),
                if (preset == PaymentPreset.creditCardEmi)
                  const Text(
                    'Use when the original card purchase is already in Activity.',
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
                DropdownButtonFormField<String>(
                  initialValue: app.transactions.any((t) => t.id == record)
                      ? record
                      : '',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Related transaction',
                  ),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('None')),
                    for (final t in app.transactions)
                      DropdownMenuItem(
                        value: t.id,
                        child: Text(
                          '${t.title} · ${planAmount(t.amountPaise)}',
                          overflow: TextOverflow.ellipsis,
                        ),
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
                TextFormField(
                  controller: amount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: switch (type) {
                      PlanType.investment => 'Current value (₹)',
                      PlanType.loan => 'Outstanding principal (₹)',
                      PlanType.card => 'Statement balance (₹)',
                      PlanType.bill when once => 'Deposit principal (₹)',
                      PlanType.bill when variable =>
                        'Estimated amount (optional, ₹)',
                      _ => 'Amount (₹)',
                    },
                  ),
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
                TextFormField(
                  controller: basis,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: InputDecoration(
                    labelText: type == PlanType.investment
                        ? 'Total contributed (₹)'
                        : 'Interest due (₹)',
                  ),
                  validator: (v) =>
                      v != null &&
                          v.isNotEmpty &&
                          double.tryParse(v) != 0 &&
                          parseRupees(v) == null
                      ? 'Enter a valid amount'
                      : null,
                ),
              if (type == PlanType.investment)
                DropdownButtonFormField<String>(
                  initialValue:
                      app.activeAccounts.any(
                        (a) => a.id == account && a.icon == 'invest',
                      )
                      ? account
                      : '',
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Investment account',
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('Track separately'),
                    ),
                    for (final a in app.activeAccounts.where(
                      (a) => a.icon == 'invest',
                    ))
                      DropdownMenuItem(value: a.id, child: AccountLabel(a)),
                  ],
                  onChanged: (v) => account = v,
                ),
              if (type == PlanType.bill && !app.together && !preset.transfer)
                DropdownButtonFormField<bool>(
                  key: ValueKey(preset),
                  isExpanded: true,
                  initialValue: transfer,
                  decoration: const InputDecoration(labelText: 'Plan type'),
                  items: const [
                    DropdownMenuItem(value: false, child: Text('Expense')),
                    DropdownMenuItem(value: true, child: Text('Transfer')),
                  ],
                  onChanged: (value) =>
                      setState(() => transfer = value ?? false),
                ),
              if (payment)
                DropdownButtonFormField<String>(
                  isExpanded: true,
                  initialValue: selected?.id,
                  decoration: InputDecoration(
                    labelText: transfer ? 'From account' : 'Payment account',
                  ),
                  items: [
                    for (final a in sources)
                      DropdownMenuItem(value: a.id, child: AccountLabel(a)),
                  ],
                  onChanged: (v) => setState(() => account = v),
                  validator: (v) =>
                      selected == null ? 'Choose an active account' : null,
                ),
              if (transfer)
                DropdownButtonFormField<String>(
                  key: ValueKey((selected?.id, preset)),
                  isExpanded: true,
                  initialValue: target?.id,
                  decoration: InputDecoration(
                    labelText: preset == PaymentPreset.jewellery
                        ? 'Offline Gold Plan'
                        : 'To account',
                  ),
                  items: [
                    for (final a in destinations)
                      DropdownMenuItem(value: a.id, child: AccountLabel(a)),
                  ],
                  onChanged: (value) =>
                      setState(() => destinationAccount = value ?? ''),
                  validator: (value) => value == null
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
                      PaymentPreset.sip => 'invest',
                      PaymentPreset.rd => TermDepositType.recurring.icon,
                      PaymentPreset.fd => TermDepositType.fixed.icon,
                      PaymentPreset.creditCardEmi => 'card',
                      _ => 'bank',
                    },
                  ),
                ),
              if (canLinkGoal && availableGoals.isNotEmpty)
                DropdownButtonFormField<String>(
                  key: ValueKey(('goal', selected?.id, destinationAccount)),
                  isExpanded: true,
                  initialValue: linkedGoal ?? '',
                  decoration: const InputDecoration(labelText: 'Link to goal'),
                  items: [
                    const DropdownMenuItem(value: '', child: Text('None')),
                    for (final goal in availableGoals)
                      DropdownMenuItem(value: goal.id, child: Text(goal.title)),
                  ],
                  onChanged: (value) => setState(() {
                    goalId = value;
                    if (value != null && value.isNotEmpty) autoPost = false;
                  }),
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
                  onSelected: (value) => setState(() => date = value),
                ),
              ],
              if (type == PlanType.bill &&
                  !once &&
                  linkedGoal == null &&
                  !variable &&
                  preset == PaymentPreset.custom)
                SwitchListTile(
                  title: const Text('Record automatically when due'),
                  subtitle: const Text(
                    'Due occurrences enter your ledger when you open the app. No money is moved.',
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
              if (type == PlanType.receipt) ...[
                if (_photoBytes case final bytes?)
                  Image.memory(
                    bytes,
                    height: 160,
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
                maxLines: type == PlanType.receipt ? 6 : 2,
                decoration: InputDecoration(
                  labelText: type == PlanType.rule || (payment && !transfer)
                      ? 'Category'
                      : type == PlanType.receipt
                      ? 'Review receipt text'
                      : 'Notes',
                ),
                validator: (v) =>
                    type == PlanType.rule && (v ?? '').trim().isEmpty
                    ? 'Enter a category'
                    : null,
              ),
              FilledButton(
                onPressed: processing
                    ? null
                    : () {
                        if (!validateVisibleFields(form)) return;
                        if (type == PlanType.bill &&
                            repeats &&
                            ends != null &&
                            paymentDay(ends!).isBefore(paymentDay(date))) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'End the schedule on or after the due date.',
                              ),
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
                            const SnackBar(
                              content: Text(
                                'Choose a date on or before maturity.',
                              ),
                            ),
                          );
                          return;
                        }
                        if (type == PlanType.investment &&
                            account != null &&
                            account!.isNotEmpty &&
                            !app.activeAccounts.any((a) => a.id == account)) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(
                              content: Text(
                                'Choose an active account or track separately.',
                              ),
                            ),
                          );
                          return;
                        }
                        final old = widget.existing;
                        if (old != null && old.date != date) {
                          device?.cancelReminder(old).catchError((_) {});
                        }
                        app.saveItem(
                          PlannerItem(
                            id:
                                old?.id ??
                                DateTime.now().microsecondsSinceEpoch
                                    .toString(),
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
                                preset == PaymentPreset.custom &&
                                linkedGoal == null &&
                                !variable &&
                                autoPost,
                            payment: type != PlanType.bill
                                ? const PlannedPayment()
                                : PlannedPayment(
                                    preset: preset,
                                    everyDays: !once && daily
                                        ? int.parse(days.text.trim())
                                        : 0,
                                    paymentsLeft: repeats
                                        ? int.tryParse(count.text.trim())
                                        : null,
                                    endDate: repeats ? ends : null,
                                    variableAmount: !once && variable,
                                  ),
                            anchorDay: old?.date == date
                                ? old!.anchorDay
                                : date.day,
                            account: type == PlanType.investment
                                ? (account ?? '')
                                : (selected?.id ?? ''),
                            destinationAccount: transfer
                                ? destinationAccount
                                : old?.repaymentCardId ?? '',
                            done: old?.done ?? false,
                            attachment: _photo,
                            recordId: record,
                            cycleStart: cycle,
                          ),
                          goalId: type == PlanType.bill
                              ? linkedGoal ?? ''
                              : null,
                        );
                        if (type == PlanType.bill && !once && autoPost) {
                          app.recordDueBills(DateTime.now());
                        }
                        Navigator.pop(context);
                      },
                child: const Text('Save'),
              ),
              if (widget.existing != null)
                TextButton(
                  onPressed: () async {
                    if (await confirmRemoval(context) && context.mounted) {
                      device
                          ?.cancelReminder(widget.existing!)
                          .catchError((_) {});
                      app.removeItem(widget.existing!.id);
                      Navigator.pop(context);
                    }
                  },
                  child: const Text('Delete entry'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
