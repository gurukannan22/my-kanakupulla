import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/budget.dart';
import '../theme.dart';
import '../widgets.dart';
import 'add_sheet.dart' show parseRupees;

class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({super.key});
  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen> {
  static const _periodLabels = {1: 'Monthly', 3: 'Quarterly', 12: 'Yearly'};
  int _offset = 0;
  int _period = 1;
  bool _remaining = false;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final periods = {
      ..._periodLabels,
      for (final budget in app.budgets)
        if (!_periodLabels.containsKey(budget.periodMonths))
          budget.periodMonths: '${budget.periodMonths} months',
    };
    final period = periods.containsKey(_period) ? _period : 1;
    final currentStart = (app.month.month - 1) ~/ period * period + 1;
    final month = DateTime(app.month.year, currentStart + _offset * period);
    final end = DateTime(month.year, (month.month + period).clamp(1, 13), 0);
    final periodTitle = switch (period) {
      1 => monthYear(month),
      12 => month.year.toString(),
      _ => '${monthYear(month)} – ${monthYear(end)}',
    };
    final budgets = app.budgets.where((b) => b.periodMonths == period).toList();
    final transactions = app.transactions;
    return SubPage(
      title: 'Budgets',
      subtitle: app.together ? 'Together' : 'Personal spending limits',
      children: [
        Segmented<int>(
          options: periods,
          value: period,
          onChanged: (value) => setState(() {
            _period = value;
            _offset = 0;
          }),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            IconButton(
              tooltip: 'Previous budget period',
              onPressed: () => setState(() => _offset--),
              icon: const Icon(Icons.chevron_left),
            ),
            Expanded(
              child: Text(
                periodTitle,
                textAlign: TextAlign.center,
                style: K.h3,
              ),
            ),
            IconButton(
              tooltip: 'Next budget period',
              onPressed: () => setState(() => _offset++),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (budgets.isEmpty)
          EmptyState(
            title: 'No ${periods[period]!.toLowerCase()} budgets',
            message: 'Set a limit for a category or all spending.',
            icon: Icons.pie_chart_outline,
          )
        else ...[
          Segmented<bool>(
            options: const {false: 'Spent (%)', true: 'Remaining (INR)'},
            value: _remaining,
            onChanged: (value) => setState(() => _remaining = value),
          ),
          const SizedBox(height: 12),
          for (final budget in budgets) ...[
            _budgetCard(
              context,
              budget,
              budgetSpent(budget, transactions, month),
              app.showBalance,
            ),
            const SizedBox(height: 10),
          ],
        ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => _edit(context, null, period: period),
          icon: const Icon(Icons.add),
          label: const Text('Add budget'),
        ),
      ],
    );
  }

  Widget _budgetCard(
    BuildContext context,
    Budget budget,
    int spent,
    bool visible,
  ) {
    final limit = budget.limitPaise;
    final remaining = limit - spent;
    final used = spent / limit;
    final progress = _remaining ? 1 - used : used;
    final color = used >= 1
        ? K.destructive
        : used >= .8
        ? K.sand.fg
        : K.positive;
    final primary = !visible
        ? 'Amounts hidden'
        : _remaining
        ? (remaining < 0
              ? '${money(-remaining)} over limit'
              : '${money(remaining)} left')
        : '${(used * 100).toStringAsFixed(0)}% used';
    return KCard(
      onTap: () => _edit(context, budget),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(budget.title, style: K.h3)),
              const Icon(Icons.chevron_right_rounded, color: K.muted),
            ],
          ),
          Text(budget.category ?? 'All spending', style: K.label),
          if (visible) ...[
            const SizedBox(height: 12),
            Text(primary, style: K.bodyStrong.copyWith(color: color)),
            const SizedBox(height: 6),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: progress.clamp(0.0, 1.0)),
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 240),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => LinearProgressIndicator(
                value: value,
                semanticsLabel: _remaining ? 'Budget remaining' : 'Budget used',
                semanticsValue: '${(value * 100).round()}',
                minHeight: 7,
                color: color,
                backgroundColor: K.soft,
                borderRadius: BorderRadius.circular(8),
              ),
            ),
            const SizedBox(height: 8),
            Text('${money(spent)} spent of ${money(limit)}', style: K.label),
          ] else
            Text(primary, style: K.label),
        ],
      ),
    );
  }

  void _edit(BuildContext context, Budget? budget, {int period = 1}) =>
      Navigator.of(context).push(
        MaterialPageRoute<void>(
          builder: (_) => BudgetEditor(existing: budget, initialPeriod: period),
        ),
      );
}

class BudgetEditor extends StatefulWidget {
  const BudgetEditor({super.key, this.existing, this.initialPeriod = 1});
  final int initialPeriod;
  final Budget? existing;
  @override
  State<BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<BudgetEditor> {
  late int period = widget.existing?.periodMonths ?? widget.initialPeriod;
  final form = GlobalKey<FormState>();
  late final TextEditingController title, category, limit;
  @override
  void initState() {
    super.initState();
    final b = widget.existing;
    title = TextEditingController(text: b?.title);
    category = TextEditingController(text: b?.category);
    limit = TextEditingController(
      text: b == null
          ? ''
          : '${b.limitPaise ~/ 100}.${(b.limitPaise % 100).toString().padLeft(2, '0')}',
    );
  }

  @override
  void dispose() {
    title.dispose();
    category.dispose();
    limit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      title: Text(widget.existing == null ? 'Add budget' : 'Edit budget'),
    ),
    body: Form(
      key: form,
      child: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          TextFormField(
            controller: title,
            decoration: const InputDecoration(labelText: 'Budget name'),
            validator: (v) =>
                v == null || v.trim().isEmpty ? 'Enter a name' : null,
          ),
          const SizedBox(height: 14),
          DropdownButtonFormField<int>(
            isExpanded: true,
            key: const ValueKey('budget-period'),
            initialValue: period,
            decoration: const InputDecoration(labelText: 'Budget period'),
            items: [
              for (final e in {
                1: 'Monthly',
                3: 'Quarterly',
                12: 'Yearly',
                if (!const {1, 3, 12}.contains(period))
                  period: '$period months (existing)',
              }.entries)
                DropdownMenuItem(
                  value: e.key,
                  child: Text(
                    e.value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
            onChanged: (v) => setState(() => period = v ?? 1),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: limit,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: const InputDecoration(
              labelText: 'Spending limit',
              prefixText: '₹ ',
            ),
            validator: (v) =>
                parseRupees(v ?? '') == null ? 'Enter a positive amount' : null,
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: category,
            decoration: const InputDecoration(
              labelText: 'Category',
              helperText: 'Leave blank for all expenses; otherwise use an existing category.',
              helperMaxLines: 3,
            ),
          ),
          const SizedBox(height: 24),
          FilledButton(
            onPressed: () {
              if (!form.currentState!.validate()) return;
              final app = AppScope.of(context);
              app.saveBudget(
                Budget(
                  id:
                      widget.existing?.id ??
                      DateTime.now().microsecondsSinceEpoch.toString(),
                  workspaceId: widget.existing?.workspaceId ?? app.workspace,
                  title: title.text.trim(),
                  periodMonths: period,
                  limitPaise: parseRupees(limit.text)!,
                  category: category.text.trim().isEmpty
                      ? null
                      : category.text.trim(),
                ),
              );
              Navigator.pop(context);
            },
            child: const Text('Save budget'),
          ),
          if (widget.existing != null)
            TextButton(
              onPressed: () {
                AppScope.of(context).deleteBudget(widget.existing!.id);
                Navigator.pop(context);
              },
              child: const Text('Delete budget'),
            ),
        ],
      ),
    ),
  );
}
