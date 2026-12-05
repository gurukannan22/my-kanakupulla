import 'package:flutter/material.dart';

import '../app_scope.dart';
import '../../domain/budget.dart';
import '../theme.dart';
import '../widgets.dart';
import '../../domain/money.dart' show parseRupees;

class BudgetsScreen extends StatefulWidget {
  const BudgetsScreen({super.key});
  @override
  State<BudgetsScreen> createState() => _BudgetsScreenState();
}

class _BudgetsScreenState extends State<BudgetsScreen> {
  static const _periodLabels = {1: 'Monthly', 3: 'Quarterly', 12: 'Yearly'};

  /// Tab key for budgets that cover one date range and do not repeat.
  static const _oneTime = 0;
  static Color get _onTrack =>
      K.pick(const Color(0xff5cc98a), const Color(0xff1e8a47));
  static Color get _warning =>
      K.pick(const Color(0xffe8b04a), const Color(0xffb7791f));
  static Color get _track => K.track;
  int _offset = 0;
  int _period = 1;
  bool _remaining = false;
  bool _byUsage = false;

  String _plain(int paise) =>
      money(paise, showPaise: true).replaceFirst('₹', '');

  Color _statusColor(double used) => used >= 1
      ? K.destructive
      : used >= .8
      ? _warning
      : _onTrack;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final periods = {
      ..._periodLabels,
      for (final budget in app.budgets)
        if (!budget.oneTime && !_periodLabels.containsKey(budget.periodMonths))
          budget.periodMonths: '${budget.periodMonths} months',
      _oneTime: 'One-time',
    };
    final keys = periods.keys.toList();
    final period = periods.containsKey(_period) ? _period : 1;
    final oneTime = period == _oneTime;
    final today = DateUtils.dateOnly(DateTime.now());
    final budgets = app.budgets
        .where(
          (b) => oneTime ? b.oneTime : !b.oneTime && b.periodMonths == period,
        )
        .toList();
    late final DateTime month, end;
    if (oneTime) {
      // One-time budgets each have their own dates; the status card spans
      // from the earliest start to the latest end.
      month = budgets.isEmpty
          ? today
          : budgets
                .map((b) => b.startDate!)
                .reduce((a, b) => a.isBefore(b) ? a : b);
      end = budgets.isEmpty
          ? today
          : budgets
                .map((b) => b.endDate!)
                .reduce((a, b) => a.isAfter(b) ? a : b);
    } else {
      final currentStart = (app.month.month - 1) ~/ period * period + 1;
      month = DateTime(app.month.year, currentStart + _offset * period);
      end = DateTime(month.year, month.month + period, 0);
    }
    final periodTitle = _offset == 0
        ? switch (period) {
            1 => 'This month',
            3 => 'This quarter',
            12 => 'This year',
            _ => 'This period',
          }
        : switch (period) {
            1 => monthYear(month),
            12 => month.year.toString(),
            _ => '${monthYear(month)} – ${monthYear(end)}',
          };
    final transactions = app.transactions;
    final spentOf = {
      for (final b in budgets)
        b.id: budgetSpent(b, transactions, month, through: today),
    };
    if (_byUsage) {
      budgets.sort(
        (a, b) => (spentOf[b.id]! / b.limitPaise).compareTo(
          spentOf[a.id]! / a.limitPaise,
        ),
      );
    }
    return DefaultTabController(
      key: ValueKey(keys.length),
      length: keys.length,
      initialIndex: keys.indexOf(period),
      child: Scaffold(
        backgroundColor: K.canvas,
        appBar: AppBar(
          backgroundColor: K.appBar,
          title: const Text('Budgets'),
          bottom: TabBar(
            isScrollable: keys.length > 4,
            indicatorSize: TabBarIndicatorSize.label,
            indicator: UnderlineTabIndicator(
              borderSide: BorderSide(color: K.text, width: 3),
              borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
            ),
            labelColor: K.text,
            unselectedLabelColor: K.text,
            labelStyle: const TextStyle(fontSize: 15),
            dividerColor: Colors.transparent,
            onTap: (i) => setState(() {
              _period = keys[i];
              _offset = 0;
            }),
            tabs: [for (final k in keys) Tab(text: periods[k])],
          ),
        ),
        floatingActionButton: FloatingActionButton(
          tooltip: 'Add budget',
          backgroundColor: K.button,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          onPressed: () => _edit(context, null, period: period),
          child: const Icon(Icons.add_rounded, size: 32),
        ),
        bottomNavigationBar: oneTime ? null : _periodNavigator(periodTitle),
        body: budgets.isEmpty
            ? Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(32, 24, 32, 96),
                  child: Column(
                    children: [
                      Container(
                        width: 180,
                        height: 180,
                        decoration: BoxDecoration(
                          color: K.pick(
                            const Color(0xfff6d7c3),
                            const Color(0xfffbe3d3),
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.savings_outlined,
                          size: 84,
                          color: Color(0xffd9785a),
                        ),
                      ),
                      const SizedBox(height: 28),
                      Text(
                        'No ${periods[period]!.toLowerCase()} budgets',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: K.text, fontSize: 19),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        oneTime
                            ? 'Set a limit for a trip, a festival or any other '
                                  'stretch of days. It does not repeat.'
                            : 'Set a limit for a category or all spending, and see '
                                  'how much is safe to spend before the period ends.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: K.muted,
                          fontSize: 15,
                          height: 1.45,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            : ListView(
                padding: const EdgeInsets.only(bottom: 96),
                children: [
                  _statusCard(
                    context,
                    budgets,
                    spentOf,
                    month,
                    end,
                    today,
                    app.showBalance,
                  ),
                  const SizedBox(height: 28),
                  const DemoFooter(),
                ],
              ),
      ),
    );
  }

  Widget _periodNavigator(String title) => SafeArea(
    top: false,
    child: Container(
      color: K.appBar,
      padding: const EdgeInsets.fromLTRB(13, 7, 13, 7),
      child: Container(
        height: 34,
        decoration: ShapeDecoration(color: K.button, shape: StadiumBorder()),
        child: Row(
          children: [
            _navArrow(
              Icons.chevron_left_rounded,
              'Previous budget period',
              () => setState(() => _offset--),
            ),
            Expanded(
              child: Container(
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: K.pick(
                    const Color(0xff161616),
                    const Color(0xff2a5bb5),
                  ),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ),
            ),
            _navArrow(
              Icons.chevron_right_rounded,
              'Next budget period',
              () => setState(() => _offset++),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _navArrow(IconData icon, String tooltip, VoidCallback onTap) =>
      IconButton(
        tooltip: tooltip,
        onPressed: onTap,
        constraints: const BoxConstraints(minWidth: 56, minHeight: 34),
        padding: EdgeInsets.zero,
        icon: Icon(icon, color: Colors.white, size: 24),
      );

  Widget _statusCard(
    BuildContext context,
    List<Budget> budgets,
    Map<String, int> spentOf,
    DateTime start,
    DateTime end,
    DateTime today,
    bool visible,
  ) {
    final asOf = today.isBefore(start)
        ? start
        : today.isAfter(end)
        ? end
        : today;
    final totalLimit = budgets.fold<int>(0, (sum, b) => sum + b.limitPaise);
    final totalSpent = budgets.fold<int>(0, (sum, b) => sum + spentOf[b.id]!);
    final totalLeft = totalLimit - totalSpent;
    // Count dates, not hours; local daylight-saving changes can shorten a day.
    DateTime calendarDate(DateTime date) =>
        DateTime.utc(date.year, date.month, date.day);
    final firstDay = calendarDate(start);
    final days = calendarDate(end).difference(firstDay).inDays + 1;
    final elapsed = (calendarDate(asOf).difference(firstDay).inDays + 1).clamp(
      1,
      days,
    );
    final forecast = today.isBefore(start)
        ? 0
        : (totalSpent * days / elapsed).round();
    final maxLimit = budgets.fold<int>(
      1,
      (m, b) => b.limitPaise > m ? b.limitPaise : m,
    );
    int pct(int a, int b) => b <= 0 ? 0 : (a * 100 / b).round();
    final statuses = {
      for (final b in budgets) _statusColor(spentOf[b.id]! / b.limitPaise),
    };
    final grey = TextStyle(color: K.muted, fontSize: 14);
    return Container(
      color: K.surface,
      padding: const EdgeInsets.fromLTRB(13, 14, 13, 14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Status as of ${monthShort(asOf.month)} ${asOf.day}',
                      style: TextStyle(
                        color: K.text,
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'In INR',
                      style: TextStyle(color: K.faint, fontSize: 12),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: _byUsage ? 'Sort by name' : 'Sort by amount used',
                onPressed: () => setState(() => _byUsage = !_byUsage),
                icon: Icon(Icons.swap_vert_rounded, color: K.muted, size: 26),
              ),
            ],
          ),
          const SizedBox(height: 14),
          _modeSwitch(),
          const SizedBox(height: 12),
          if (!visible)
            Text('Amounts hidden', textAlign: TextAlign.right, style: grey)
          else ...[
            Padding(
              padding: const EdgeInsets.only(right: 26),
              child: Text(
                _remaining
                    ? 'Total left to spend: ${money(totalLeft, showPaise: true)}'
                    : 'Total spend: ${pct(totalSpent, totalLimit)}% of '
                          '${money(totalLimit, showPaise: true)}',
                textAlign: TextAlign.right,
                style: grey,
              ),
            ),
            const SizedBox(height: 4),
            for (final budget in budgets)
              _budgetRow(context, budget, spentOf[budget.id]!, maxLimit),
          ],
          const SizedBox(height: 12),
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final (color, label) in [
                (_onTrack, 'On Track'),
                (_warning, 'Close to limit'),
                (K.destructive, 'Overspent'),
              ])
                if (statuses.contains(color))
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Text(
                        label,
                        style: TextStyle(color: K.muted, fontSize: 13),
                      ),
                    ],
                  ),
            ],
          ),
          const SizedBox(height: 12),
          Divider(height: 1, color: K.divider),
          const SizedBox(height: 14),
          if (visible)
            Padding(
              padding: const EdgeInsets.only(right: 26),
              child: Text(
                _remaining
                    ? 'Expected balance at end: ${money(totalLimit - forecast)}'
                    : 'Forecasted spend at end: ${pct(forecast, totalLimit)}%',
                textAlign: TextAlign.right,
                style: grey,
              ),
            ),
        ],
      ),
    );
  }

  Widget _modeSwitch() {
    Widget half(bool remaining, String label) {
      final selected = _remaining == remaining;
      return Expanded(
        child: Semantics(
          button: true,
          selected: selected,
          child: InkWell(
            onTap: () => setState(() => _remaining = remaining),
            child: Container(
              alignment: Alignment.center,
              color: selected ? K.button : Colors.transparent,
              child: Text(
                label,
                style: TextStyle(
                  color: selected
                      ? K.pick(const Color(0xff111111), Colors.white)
                      : K.text,
                  fontSize: 15,
                ),
              ),
            ),
          ),
        ),
      );
    }

    return Container(
      height: 34,
      clipBehavior: Clip.antiAlias,
      decoration: ShapeDecoration(
        shape: StadiumBorder(side: BorderSide(color: K.outline)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [half(false, 'Spent (%)'), half(true, 'Remains (INR)')],
      ),
    );
  }

  Widget _budgetRow(
    BuildContext context,
    Budget budget,
    int spent,
    int maxLimit,
  ) {
    final limit = budget.limitPaise;
    final used = spent / limit;
    final left = limit - spent;
    final color = _statusColor(used);
    final value = _remaining
        ? (left > 0 ? left / maxLimit : 0.0)
        : used.clamp(0.0, 1.0);
    final caption = _remaining
        ? (left < 0 ? '−${_plain(-left)}' : _plain(left))
        : '${(used * 100).round()}% of ${_plain(limit)}';
    return InkWell(
      onTap: () => _edit(context, budget),
      child: Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          budget.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(color: K.text, fontSize: 15),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          caption,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.end,
                          style: TextStyle(color: K.text, fontSize: 15),
                        ),
                      ),
                    ],
                  ),
                  if (budget.oneTime) ...[
                    const SizedBox(height: 2),
                    Text(
                      budgetRange(budget),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: K.muted, fontSize: 12),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Semantics(
                    label: _remaining ? 'Budget remaining' : 'Budget used',
                    value: '${(value * 100).round()}%',
                    child: TweenAnimationBuilder<double>(
                      tween: Tween(begin: 0, end: value.toDouble()),
                      duration: MediaQuery.disableAnimationsOf(context)
                          ? Duration.zero
                          : const Duration(milliseconds: 240),
                      curve: Curves.easeOutCubic,
                      builder: (context, v, _) => Container(
                        height: 10,
                        decoration: BoxDecoration(
                          color: _remaining ? Colors.transparent : _track,
                          borderRadius: BorderRadius.circular(3),
                        ),
                        alignment: _remaining
                            ? Alignment.centerRight
                            : Alignment.centerLeft,
                        child: FractionallySizedBox(
                          widthFactor: v,
                          heightFactor: 1,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 6),
            Semantics(
              button: true,
              label: 'Edit ${budget.title}',
              excludeSemantics: true,
              child: Container(
                width: 20,
                height: 22,
                decoration: BoxDecoration(
                  color: K.soft,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Icon(
                  Icons.chevron_right_rounded,
                  color: K.button,
                  size: 20,
                ),
              ),
            ),
          ],
        ),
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
              final app = AppScope.of(context);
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

/// "1 Dec – 7 Dec 2026" style label for a one-time budget's dates.
String budgetRange(Budget budget) {
  final a = budget.startDate!, b = budget.endDate!;
  final left = a.year == b.year
      ? '${a.day} ${monthShort(a.month)}'
      : '${a.day} ${monthShort(a.month)} ${a.year}';
  return '$left – ${b.day} ${monthShort(b.month)} ${b.year}';
}
