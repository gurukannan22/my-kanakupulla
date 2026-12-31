part of 'month_plan_screen.dart';

/// Money that is expected to come in, for one month or for every month.
class IncomeForm extends ConsumerStatefulWidget implements TintedPage {
  const IncomeForm({super.key, required this.month, this.existing});
  final DateTime month;
  final ExpectedIncome? existing;

  @override
  Color pageTint(BuildContext context) => AppFeature.budgets.color;

  @override
  ConsumerState<IncomeForm> createState() => _IncomeFormState();
}

class _IncomeFormState extends ConsumerState<IncomeForm> {
  final _form = GlobalKey<FormState>();
  late final _title = TextEditingController(text: widget.existing?.title);
  late final _amount = TextEditingController(
    text: widget.existing == null ? '' : rupeeInput(widget.existing!.amount),
  );
  late int _day = widget.existing?.day ?? 1;
  late bool _everyMonth =
      widget.existing != null && widget.existing!.month == null;
  bool _edited = false;

  @override
  void dispose() {
    _title.dispose();
    _amount.dispose();
    super.dispose();
  }

  void _save() {
    if (!validateVisibleFields(_form)) return;
    final app = ref.read(bookControllerProvider);
    app.changeMonthPlans(
      app.monthPlans.withIncome(
        ExpectedIncome(
          id:
              widget.existing?.id ??
              DateTime.now().microsecondsSinceEpoch.toString(),
          title: _title.text.trim(),
          amount: parseRupees(_amount.text)!,
          day: _day,
          month: _everyMonth ? null : monthKey(widget.month),
        ),
      ),
      widget.month,
    );
    Navigator.pop(context);
  }

  void _delete() {
    final app = ref.read(bookControllerProvider);
    final before = app.monthPlans;
    app.changeMonthPlans(
      before.withoutIncome(widget.existing!.id),
      widget.month,
    );
    showUndo(
      ScaffoldMessenger.of(context),
      '${widget.existing!.title} removed from your plan',
      () => app.changeMonthPlans(before, widget.month),
    );
    Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) => FormPage(
    formKey: _form,
    title: 'Money coming in',
    subtitle: 'Used for planning only. Record it when it arrives.',
    saveLabel: 'Save',
    hasEdits: _edited,
    onChanged: () => setState(() => _edited = true),
    onSave: _save,
    actions: [
      if (widget.existing != null)
        IconButton(
          tooltip: 'Remove from plan',
          onPressed: _delete,
          icon: const Icon(Icons.delete_outline_rounded),
        ),
    ],
    children: [
      TextFormField(
        controller: _title,
        textCapitalization: TextCapitalization.sentences,
        maxLength: 60,
        decoration: const InputDecoration(
          labelText: 'Name',
          hintText: 'Salary, freelance work, rent...',
          counterText: '',
        ),
        validator: (value) =>
            (value ?? '').trim().isEmpty ? 'Enter a name' : null,
      ),
      const SizedBox(height: K.s3),
      AmountField(
        controller: _amount,
        labelText: 'Amount',
        validator: positiveRupees(),
      ),
      const SizedBox(height: K.s3),
      BillingDayField(
        label: 'Comes around',
        question: 'Pick the day it usually arrives.',
        value: _day,
        canClear: false,
        onSelected: (day) => setState(() {
          _day = day ?? _day;
          _edited = true;
        }),
      ),
      const SizedBox(height: K.s4),
      Segmented<bool>(
        options: {
          false: 'Only ${monthName(widget.month.month)}',
          true: 'Every month',
        },
        value: _everyMonth,
        onChanged: (value) => setState(() {
          _everyMonth = value;
          _edited = true;
        }),
      ),
    ],
  );
}
