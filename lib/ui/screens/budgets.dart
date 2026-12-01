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
  int offset = 0;
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final month = DateTime(app.month.year, app.month.month + offset);
    return SubPage(
      eyebrow: 'Budgets',
      title: 'Make space for your plans.',
      subtitle:
          'Spending limits for ${app.together ? 'Together' : 'your personal space'} · ${monthYear(month)}',
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            IconButton(
              tooltip: 'Previous month',
              onPressed: () => setState(() => offset--),
              icon: const Icon(Icons.chevron_left),
            ),
            Flexible(
              child: Text(monthYear(month), textAlign: TextAlign.center),
            ),
            IconButton(
              tooltip: 'Next month',
              onPressed: () => setState(() => offset++),
              icon: const Icon(Icons.chevron_right),
            ),
          ],
        ),
        if (!app.local)
          const Notice(
            'Budgets are kept in this session only. They are not saved or shared yet.',
          ),
        const SizedBox(height: 18),
        if (app.budgets.isEmpty)
          const EmptyState(
            title: 'No budgets yet',
            message: 'Set a monthly limit for all spending or one category.',
          )
        else
          for (final budget in app.budgets) ...[
            Builder(
              builder: (context) {
                final spent = budgetSpent(budget, app.transactions, month);
                final difference = budget.limitPaise - spent;
                return KCard(
                  onTap: () => _edit(context, budget),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(budget.title, style: K.h3)),
                          const Icon(Icons.chevron_right),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${app.showBalance ? money(spent) : '₹ ••••'} of ${app.showBalance ? money(budget.limitPaise) : '₹ ••••'}',
                        style: K.small,
                      ),
                      const SizedBox(height: 12),
                      Text(switch (budget.periodMonths) {
                        3 => 'Quarterly limit',
                        12 => 'Annual limit',
                        _ => 'Monthly limit',
                      }, style: K.small),
                      if (spent * 10 >= budget.limitPaise * 8)
                        Text(
                          spent >= budget.limitPaise
                              ? 'Budget limit reached'
                              : 'Over 80% used',
                          style: K.label,
                        ),
                      LinearProgressIndicator(
                        value: (spent / budget.limitPaise).clamp(0.0, 1.0),
                        minHeight: 7,
                        color: difference < 0 ? Colors.deepOrange : K.sage.fg,
                        backgroundColor: K.soft,
                        borderRadius: BorderRadius.circular(9),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        app.showBalance
                            ? (difference < 0
                                  ? '${money(-difference)} over limit'
                                  : '${money(difference)} remaining')
                            : 'Amounts hidden',
                        style: K.small,
                      ),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => _edit(context, null),
          icon: const Icon(Icons.add),
          label: const Text('Add budget'),
        ),
      ],
    );
  }

  void _edit(BuildContext context, Budget? budget) => Navigator.of(context)
      .push(MaterialPageRoute(builder: (_) => BudgetEditor(existing: budget)));
}

class BudgetEditor extends StatefulWidget {
  const BudgetEditor({super.key, this.existing});
  final Budget? existing;
  @override
  State<BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends State<BudgetEditor> {
  late int period = widget.existing?.periodMonths ?? 1;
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
                if (!const {1, 3, 12}.contains(widget.existing?.periodMonths) &&
                    widget.existing != null)
                  widget.existing!.periodMonths:
                      '${widget.existing!.periodMonths} months (existing)',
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
