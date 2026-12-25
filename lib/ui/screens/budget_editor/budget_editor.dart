import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../explore/app_features.dart';
import '../../../domain/budget.dart';
import '../../../domain/money.dart' show parseRupees;
import '../../common/category_picker.dart';
import '../../common/book_scope.dart';
import '../../common/confirm_removal.dart';
import '../../common/form_page.dart';
import '../../common/undo_snack.dart';
import '../../theme.dart';
import '../../common/amount_field.dart';
import '../../common/sheet_select_field.dart';
import '../../common/full_date.dart';
import '../../common/press_scale.dart';
import '../../common/page_tint.dart';
import '../../common/segmented.dart';

class BudgetEditor extends ConsumerStatefulWidget implements TintedPage {
  const BudgetEditor({super.key, this.existing, this.initialPeriod = 1});
  final int initialPeriod;
  final Budget? existing;
  @override
  Color pageTint(BuildContext context) => AppFeature.budgets.color;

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
  late bool everyone;
  @override
  void initState() {
    super.initState();
    final b = widget.existing;
    // New private budgets count Me by default; existing ones stay Everyone.
    everyone = b?.everyone ?? false;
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
      PressInk(
        onTap: onTap,
        borderRadius: BorderRadius.circular(K.rXs),
        child: InputDecorator(
          decoration: InputDecoration(
            labelText: label,
            suffixIcon: const Icon(Icons.event_outlined),
          ),
          child: Text(
            fullDate(value),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) => FormPage(
    formKey: form,
    title: widget.existing == null ? 'Add budget' : 'Edit budget',
    subtitle: null,
    saveLabel: 'Save budget',
    onSave: _save,
    actions: [
      if (widget.existing != null)
        IconButton(
          tooltip: 'Delete budget',
          icon: const Icon(Icons.delete_outline_rounded),
          onPressed: _delete,
        ),
    ],
    children: [
      TextFormField(
        controller: title,
        decoration: const InputDecoration(labelText: 'Budget name'),
        validator: (v) => v == null || v.trim().isEmpty ? 'Enter a name' : null,
      ),
      const SizedBox(height: 14),
      SheetSelectField<int>(
        key: const ValueKey('budget-period'),
        value: period,
        labelText: 'Budget period',
        searchable: false,
        options: [
          for (final e in {
            1: 'Monthly',
            3: 'Quarterly',
            12: 'Yearly',
            0: 'One-time',
            if (!const {0, 1, 3, 12}.contains(period))
              period: '$period months (existing)',
          }.entries)
            SheetSelectOption(value: e.key, label: e.value),
        ],
        onChanged: (v) => setState(() => period = v ?? 1),
      ),
      if (period == 0) ...[
        const SizedBox(height: 14),
        _dateField('Starts', start, () => _pickDate(true)),
        const SizedBox(height: 14),
        _dateField('Ends', end, () => _pickDate(false)),
      ],
      const SizedBox(height: 14),
      AmountField(
        controller: limit,
        labelText: 'Spending limit',
        validator: positiveRupees(),
      ),
      const SizedBox(height: 14),
      TextFormField(
        controller: category,
        decoration: InputDecoration(
          labelText: 'Category',
          helperText: 'Leave blank to include all expenses.',
          helperMaxLines: 3,
          suffixIcon: CategoryPickButton(
            controller: category,
            history: ref.read(bookControllerProvider).transactions,
          ),
        ),
      ),
      if ((widget.existing?.workspaceId ??
              ref.read(bookControllerProvider).workspace) ==
          'me') ...[
        const SizedBox(height: 14),
        Segmented<bool>(
          options: const {false: 'Me', true: 'Everyone'},
          value: everyone,
          onChanged: (value) => setState(() => everyone = value),
        ),
      ],
    ],
  );

  void _save() {
    if (!validateVisibleFields(form)) return;
    final app = ref.read(bookControllerProvider);
    final space = widget.existing?.workspaceId ?? app.workspace;
    app.saveBudget(
      Budget(
        id:
            widget.existing?.id ??
            DateTime.now().microsecondsSinceEpoch.toString(),
        workspaceId: space,
        title: title.text.trim(),
        periodMonths: period == 0 ? 1 : period,
        startDate: period == 0 ? start : null,
        endDate: period == 0 ? end : null,
        limitPaise: parseRupees(limit.text)!,
        category: category.text.trim().isEmpty ? null : category.text.trim(),
        everyone: space == 'together' ? true : everyone,
      ),
    );
    Navigator.pop(context);
  }

  Future<void> _delete() async {
    final app = ref.read(bookControllerProvider);
    final budget = widget.existing!;
    final messenger = ScaffoldMessenger.of(context);
    final confirmed = await confirmRemoval(
      context,
      title: 'Delete ${budget.title}?',
      message: 'Your records stay as they are.',
    );
    if (!confirmed || !mounted) return;
    app.deleteBudget(budget.id);
    showUndo(messenger, 'Budget deleted', () => app.saveBudget(budget));
    Navigator.pop(context);
  }
}
