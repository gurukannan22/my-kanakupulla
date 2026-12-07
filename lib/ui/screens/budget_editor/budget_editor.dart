import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/budget.dart';
import '../../../domain/money.dart' show parseRupees;
import '../../common/book_scope.dart';
import '../../theme.dart';

class BudgetEditor extends ConsumerStatefulWidget {
  const BudgetEditor({super.key, this.existing, this.initialPeriod = 1});
  final int initialPeriod;
  final Budget? existing;
  @override
  ConsumerState<BudgetEditor> createState() => _BudgetEditorState();
}

class _BudgetEditorState extends ConsumerState<BudgetEditor> {
  late int period = widget.existing == null
      ? widget.initialPeriod
      : widget.existing!.oneTime
      ? 0
      : widget.existing!.periodMonths;
  late DateTime start =
      widget.existing?.startDate ?? DateUtils.dateOnly(DateTime.now());
  late DateTime end =
      widget.existing?.endDate ??
      DateUtils.dateOnly(DateTime.now()).add(const Duration(days: 6));

  Future<void> _pickDate(bool isStart) async {
    final picked = await showDatePicker(
      context: context,
      initialDate: isStart ? start : end,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
      helpText: isStart ? 'Budget starts' : 'Budget ends',
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (isStart) {
        start = picked;
        if (end.isBefore(start)) end = start;
      } else {
        end = picked;
        if (start.isAfter(end)) start = end;
      }
    });
  }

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

  Widget _dateField(String label, DateTime value, VoidCallback onTap) =>
      InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(4),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: const Icon(Icons.event_outlined),
          ),
          child: Text(
            '${value.day} ${monthShort(value.month)} ${value.year}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );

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
                0: 'One-time',
                if (!const {0, 1, 3, 12}.contains(period))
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
          if (period == 0) ...[
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _dateField('Starts', start, () => _pickDate(true)),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _dateField('Ends', end, () => _pickDate(false)),
                ),
              ],
            ),
          ],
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
              final app = ref.read(bookControllerProvider);
              app.saveBudget(
                Budget(
                  id:
                      widget.existing?.id ??
                      DateTime.now().microsecondsSinceEpoch.toString(),
                  workspaceId: widget.existing?.workspaceId ?? app.workspace,
                  title: title.text.trim(),
                  periodMonths: period == 0 ? 1 : period,
                  startDate: period == 0 ? start : null,
                  endDate: period == 0 ? end : null,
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
                ref
                    .read(bookControllerProvider)
                    .deleteBudget(widget.existing!.id);
                Navigator.pop(context);
              },
              child: const Text('Delete budget'),
            ),
        ],
      ),
    ),
  );
}
