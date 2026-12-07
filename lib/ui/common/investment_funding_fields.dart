import 'package:flutter/material.dart';

import '../../domain/investment_funding.dart';
import '../../domain/ledger.dart';
import '../../domain/money.dart';
import '../../domain/planned_payment.dart';
import 'account_identity.dart';
import 'calendar_date_field.dart';

class InvestmentFundingDraft {
  String? sourceId, goalId;
  String amount = '';
  DateTime? date;
  int interval = 1;
  bool enabled = false;

  InvestmentFunding? build({
    required List<LedgerAccount> sources,
    required List<Goal> goals,
    required bool once,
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
      goalId: goals.any((goal) => goal.id == goalId) ? goalId : null,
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
    this.recurringDeposit = false,
  });

  final InvestmentFundingDraft draft;
  final List<LedgerAccount> sources;
  final List<Goal> goals;
  final bool once, recurringDeposit;
  final DateTime? ends;

  @override
  State<InvestmentFundingFields> createState() =>
      _InvestmentFundingFieldsState();
}

class _InvestmentFundingFieldsState extends State<InvestmentFundingFields> {
  @override
  Widget build(BuildContext context) {
    final draft = widget.draft;
    final once = widget.once;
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
                ? 'Add a cash or bank account to schedule a payment.'
                : 'Show this in Planned payments.',
          ),
          value: draft.enabled && widget.sources.isNotEmpty,
          onChanged: widget.sources.isEmpty
              ? null
              : (enabled) => setState(() => draft.enabled = enabled),
        ),
        if (draft.enabled && widget.sources.isNotEmpty) ...[
          DropdownButtonFormField<String>(
            isExpanded: true,
            initialValue: draft.selectedSource(widget.sources),
            decoration: const InputDecoration(labelText: 'Pay from'),
            items: [
              for (final source in widget.sources)
                DropdownMenuItem(value: source.id, child: AccountLabel(source)),
            ],
            onChanged: (id) => draft.sourceId = id,
          ),
          const SizedBox(height: 12),
          TextFormField(
            initialValue: draft.amount,
            decoration: InputDecoration(
              labelText: widget.recurringDeposit
                  ? 'Monthly investment amount (₹)'
                  : 'Payment amount (₹)',
            ),
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (amount) => draft.amount = amount,
            validator: (amount) => parseRupees(amount ?? '') == null
                ? 'Enter a positive amount'
                : null,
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
                    draft.date = date;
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
          if (widget.goals.isNotEmpty) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<String>(
              isExpanded: true,
              initialValue: widget.goals.any((goal) => goal.id == draft.goalId)
                  ? draft.goalId
                  : '',
              decoration: const InputDecoration(labelText: 'Link to goal'),
              items: [
                const DropdownMenuItem(value: '', child: Text('None')),
                for (final goal in widget.goals)
                  DropdownMenuItem(
                    value: goal.id,
                    child: Text(goal.title, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (id) => draft.goalId = id == '' ? null : id,
            ),
          ],
          if (!once && !widget.recurringDeposit) ...[
            const SizedBox(height: 12),
            DropdownButtonFormField<int>(
              isExpanded: true,
              initialValue: draft.interval,
              decoration: const InputDecoration(labelText: 'Repeat payments'),
              items: const [
                DropdownMenuItem(value: 0, child: Text('Once')),
                DropdownMenuItem(value: 1, child: Text('Monthly')),
                DropdownMenuItem(value: 3, child: Text('Quarterly')),
                DropdownMenuItem(value: 12, child: Text('Yearly')),
              ],
              onChanged: (months) => draft.interval = months ?? 1,
            ),
          ],
        ],
      ],
    );
  }
}
