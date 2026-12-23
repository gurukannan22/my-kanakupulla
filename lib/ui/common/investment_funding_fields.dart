import 'package:flutter/material.dart';

import 'dart:math' as math;

import '../../domain/earlier_instalments.dart';
import '../../domain/investment_funding.dart';
import '../../domain/ledger.dart';
import '../../domain/money.dart';
import '../../domain/planned_payment.dart';
import 'account_identity.dart';
import 'calendar_date_field.dart';
import 'amount_field.dart';
import 'paid_instalments_field.dart';
import 'sheet_select_field.dart';

class InvestmentFundingDraft {
  String? sourceId, goalId;
  String amount = '';
  DateTime? date;
  int interval = 1;
  bool enabled = false;

  /// Set once the owner corrects the number of payments already made.
  int? paidCount;

  /// Payments since the first date that are already made. [balancePaise] is
  /// null when an empty balance should follow this count.
  int paidSoFar({required int? balancePaise, required bool once}) {
    final first = date, paise = parseRupees(amount);
    if (once || interval == 0 || first == null || paise == null || paise <= 0) {
      return 0;
    }
    final today = DateTime.now();
    return switch (paidCount) {
      final count? => math.min(
        count,
        dueDatesThrough(first, today, months: interval),
      ),
      null => likelyPaidInstalments(
        first: first,
        amountPaise: paise,
        balancePaise: balancePaise,
        today: today,
        months: interval,
      ),
    };
  }

  InvestmentFunding? build({
    required List<LedgerAccount> sources,
    required List<Goal> goals,
    required bool once,
    int? balancePaise,
  }) {
    if (!enabled || sources.isEmpty || date == null) return null;
    final paise = parseRupees(amount);
    final source = selectedSource(sources);
    if (paise == null || source == null) return null;
    return InvestmentFunding(
      sourceId: source,
      amountPaise: paise,
      dueDate: date!,
      intervalMonths: once ? 0 : interval,
      paidCount: paidSoFar(balancePaise: balancePaise, once: once),
      goalId:
          sources.any((a) => a.id == source && a.kind == AccountKind.asset) &&
              goals.any((goal) => goal.id == goalId)
          ? goalId
          : null,
    );
  }

  String? selectedSource(List<LedgerAccount> sources) =>
      sources.any((a) => a.id == sourceId) ? sourceId : sources.firstOrNull?.id;
}

class InvestmentFundingFields extends StatefulWidget {
  const InvestmentFundingFields({
    super.key,
    required this.draft,
    required this.sources,
    this.goals = const [],
    required this.once,
    this.ends,
    this.balancePaise,
    this.recurringDeposit = false,
    this.onToggle,
  });

  final InvestmentFundingDraft draft;
  final List<LedgerAccount> sources;
  final List<Goal> goals;
  final bool once, recurringDeposit;
  final VoidCallback? onToggle;
  final DateTime? ends;

  /// What the account already holds, or null when it should follow the
  /// payments already made.
  final int? balancePaise;

  @override
  State<InvestmentFundingFields> createState() =>
      _InvestmentFundingFieldsState();
}

class _InvestmentFundingFieldsState extends State<InvestmentFundingFields> {
  bool get _asksPaid {
    final draft = widget.draft, first = widget.draft.date;
    return !widget.once &&
        first != null &&
        (parseRupees(draft.amount) ?? 0) > 0 &&
        dueDatesThrough(first, DateTime.now(), months: draft.interval) > 0;
  }

  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final once = widget.once;
    final paid = draft.paidSoFar(balancePaise: widget.balancePaise, once: once);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SwitchListTile(
          contentPadding: EdgeInsets.zero,
          title: Text(
            once ? 'Plan the funding payment' : 'Schedule investment payments',
          ),
          subtitle: Text(
            widget.sources.isEmpty
                ? (widget.recurringDeposit || once
                      ? 'Add a matching bank account to schedule funding.'
                      : 'Add a payment account to schedule funding.')
                : 'Show this in Planned payments.',
          ),
          value: draft.enabled && widget.sources.isNotEmpty,
          onChanged: widget.sources.isEmpty
              ? null
              : (enabled) {
                  setState(() => draft.enabled = enabled);
                  widget.onToggle?.call();
                },
        ),
        if (draft.enabled && widget.sources.isNotEmpty) ...[
          SheetSelectField<String>(
            key: ValueKey(draft.selectedSource(widget.sources)),
            value: draft.selectedSource(widget.sources),
            labelText: 'Pay from',
            options: [
              for (final source in widget.sources)
                SheetSelectOption(
                  value: source.id,
                  label: source.name,
                  searchText:
                      source.bankDetails?.bankName ??
                      source.cardDetails?.coBrand,
                  child: AccountLabel(source),
                ),
            ],
            onChanged: (id) => setState(() => draft.sourceId = id),
          ),
          const SizedBox(height: 12),
          AmountField(
            initialValue: draft.amount,
            labelText: widget.recurringDeposit
                ? 'Monthly investment amount'
                : 'Payment amount',
            onChanged: (amount) => setState(() => draft.amount = amount),
            validator: positiveRupees(),
          ),
          const SizedBox(height: 12),
          FormField<DateTime>(
            initialValue: draft.date,
            validator: (_) {
              final date = draft.date;
              if (date == null) return 'Choose a due date';
              if (widget.ends case final end?
                  when paymentDay(date).isAfter(paymentDay(end))) {
                return 'Choose a date on or before maturity';
              }
              return null;
            },
            builder: (field) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                CalendarDateField(
                  label: once ? 'Payment due date' : 'First payment due date',
                  value: draft.date,
                  onSelected: (date) {
                    setState(() {
                      draft.date = date;
                      draft.paidCount = null;
                    });
                    field.didChange(date);
                  },
                ),
                if (field.errorText case final error?)
                  Text(
                    error,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
              ],
            ),
          ),
          if (widget.goals.isNotEmpty &&
              widget.sources.any(
                (a) =>
                    a.id == draft.selectedSource(widget.sources) &&
                    a.kind == AccountKind.asset,
              )) ...[
            const SizedBox(height: 12),
            SheetSelectField<String>(
              value: widget.goals.any((goal) => goal.id == draft.goalId)
                  ? draft.goalId
                  : '',
              labelText: 'Link to goal',
              options: [
                const SheetSelectOption(value: '', label: 'None'),
                for (final goal in widget.goals)
                  SheetSelectOption(value: goal.id, label: goal.title),
              ],
              onChanged: (id) => draft.goalId = id == '' ? null : id,
            ),
          ],
          if (!once && !widget.recurringDeposit) ...[
            const SizedBox(height: 12),
            SheetSelectField<int>(
              value: draft.interval,
              labelText: 'Repeat payments',
              searchable: false,
              options: const [
                SheetSelectOption(value: 0, label: 'Once'),
                SheetSelectOption(value: 1, label: 'Monthly'),
                SheetSelectOption(value: 3, label: 'Quarterly'),
                SheetSelectOption(value: 12, label: 'Yearly'),
              ],
              onChanged: (months) => setState(() {
                draft.interval = months ?? 1;
                draft.paidCount = null;
              }),
            ),
          ],
          if (_asksPaid) ...[
            const SizedBox(height: 12),
            PaidInstalmentsField(
              first: draft.date!,
              months: draft.interval,
              count: paid,
              note: widget.balancePaise == null && paid > 0
                  ? 'The balance starts at '
                        '${money(paid * parseRupees(draft.amount)!)}.'
                  : null,
              onChanged: (count) => setState(() => draft.paidCount = count),
            ),
          ],
        ],
      ],
    );
  }
}
