import 'package:flutter/material.dart';

import '../date_fields.dart';
import '../../app_state.dart';
import '../../domain/ledger.dart';
import '../../domain/account_credit.dart';
import '../components.dart';
import '../theme.dart';
import '../widgets.dart';
import 'add_sheet.dart';
import 'home.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key, this.onAdd});
  final VoidCallback? onAdd;
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String _kind = 'All';
  String _query = '';
  final _search = TextEditingController();

  String? account;
  String? _label;
  bool _oldestFirst = false;
  DateTimeRange? range;
  final selected = <String>{};
  bool selecting = false;
  bool _reviewOnly = false;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _openFilters() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final app = AppScope.of(context);
    final accounts = app.accounts;
    final labels = _availableLabels(app.transactions);
    var label = labels.contains(_label) ? _label : null;
    var oldestFirst = _oldestFirst;
    var accountFilter = accounts.any((a) => a.id == account) ? account : null;
    var dates = range;
    final today = DateUtils.dateOnly(DateTime.now());
    final presets = {
      for (final period in AccountRecordRange.values)
        if (period != AccountRecordRange.all)
          period: DateTimeRange(start: period.startDate(today), end: today),
    };
    var review = _reviewOnly;
    final result = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (context) {
        return StatefulBuilder(
          builder: (context, setSheet) => SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Filters', style: K.h2),
                  const SizedBox(height: 14),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Account'),
                    initialValue: accountFilter ?? '',
                    items: [
                      const DropdownMenuItem(
                        value: '',
                        child: Text('All accounts'),
                      ),
                      for (final a in accounts)
                        DropdownMenuItem(
                          value: a.id,
                          child: Text(
                            a.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) =>
                        setSheet(() => accountFilter = v == '' ? null : v),
                  ),
                  if (labels.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Label'),
                      initialValue: label ?? '',
                      items: [
                        const DropdownMenuItem(
                          value: '',
                          child: Text('All labels'),
                        ),
                        for (final entry in labels)
                          DropdownMenuItem(
                            value: entry,
                            child: Text(entry, overflow: TextOverflow.ellipsis),
                          ),
                      ],
                      onChanged: (value) =>
                          setSheet(() => label = value == '' ? null : value),
                    ),
                  ],
                  const SizedBox(height: 12),
                  DropdownButtonFormField<bool>(
                    isExpanded: true,
                    initialValue: oldestFirst,
                    decoration: const InputDecoration(
                      labelText: 'Sort by date',
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: false,
                        child: Text('Newest first'),
                      ),
                      DropdownMenuItem(
                        value: true,
                        child: Text('Oldest first'),
                      ),
                    ],
                    onChanged: (value) =>
                        setSheet(() => oldestFirst = value ?? false),
                  ),
                  const SizedBox(height: 14),
                  Text('Date range', style: K.label),
                  const SizedBox(height: 4),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      ChoiceChip(
                        label: const Text('All'),
                        selected: dates == null,
                        onSelected: (_) => setSheet(() => dates = null),
                      ),
                      for (final entry in presets.entries)
                        ChoiceChip(
                          label: Text(entry.key.label),
                          selected: dates == entry.value,
                          onSelected: (_) =>
                              setSheet(() => dates = entry.value),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  PickerField(
                    label: 'Custom range',
                    value: dates == null
                        ? 'All dates'
                        : '${dayMonth(dates!.start)} – ${dayMonth(dates!.end)}',
                    clearTooltip: 'Clear dates',
                    onClear: dates == null
                        ? null
                        : () => setSheet(() => dates = null),
                    onOpen: () async {
                      final r = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(1900),
                        lastDate: DateTime(2200, 12, 31),
                        initialDateRange: dates,
                      );
                      if (r != null && context.mounted) {
                        setSheet(() => dates = r);
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  KCard(
                    padding: EdgeInsets.zero,
                    child: SwitchListTile(
                      value: review,
                      onChanged: (v) => setSheet(() => review = v),
                      title: Text('Needs review only', style: K.title),
                      subtitle: Text(
                        'Records detected automatically and not yet confirmed',
                        style: K.small,
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    onPressed: () => Navigator.pop(context, review),
                    child: const Text('Apply filters'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (result != null && mounted) {
      setState(() {
        _reviewOnly = result;
        account = accountFilter;
        range = dates;
        _label = label;
        _oldestFirst = oldestFirst;
      });
    }
  }

  List<String> _availableLabels(Iterable<LedgerTransaction> records) =>
      records
          .expand((t) => t.labels)
          .where((label) => label.trim().isNotEmpty)
          .toSet()
          .toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final q = _query.trim().toLowerCase();
    final filteredAccount = app.accounts
        .where((a) => a.id == account)
        .firstOrNull;
    final transactions = app.transactions;
    final activeLabel = transactions.any((t) => t.labels.contains(_label))
        ? _label
        : null;
    final list = transactions.where((t) {
      if (activeLabel != null && !t.labels.contains(activeLabel)) return false;
      if (_kind != 'All' && recordTypeLabel(t) != _kind) return false;
      if (_reviewOnly && t.status != RecordStatus.needsReview) return false;
      if (filteredAccount != null &&
          !t.postings.any((p) => p.accountId == filteredAccount.id)) {
        return false;
      }
      final date = DateUtils.dateOnly(t.date.toLocal());
      if (range != null &&
          (date.isBefore(range!.start) || date.isAfter(range!.end))) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q) ||
          t.labels.any((l) => l.toLowerCase().contains(q));
    }).toList();
    if (_oldestFirst) {
      list.sort((a, b) => a.date.compareTo(b.date));
    }
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
          sliver: SliverList.list(
            children: [
              const PageHeading(
                title: 'Activity',
                subtitle: 'Find and manage your transactions.',
              ),
              const SizedBox(height: 22),
              const WorkspaceSwitch(),
              ChipRow(
                options: const [
                  'All',
                  'Expense',
                  'Income',
                  'Transfer',
                  'Adjustment',
                ],
                selected: _kind,
                onSelected: (v) => setState(() => _kind = v),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final search = TextField(
                    controller: _search,
                    onChanged: (v) => setState(() => _query = v),
                    decoration: InputDecoration(
                      labelText: 'Search transactions',
                      prefixIcon: const Icon(Icons.search_rounded, size: 20),
                      suffixIcon: _query.isEmpty
                          ? null
                          : IconButton(
                              tooltip: 'Clear search',
                              onPressed: () => setState(() {
                                _search.clear();
                                _query = '';
                              }),
                              icon: const Icon(Icons.close_rounded),
                            ),
                      isDense: true,
                    ),
                  );
                  final count =
                      (_reviewOnly ? 1 : 0) +
                      (filteredAccount != null ? 1 : 0) +
                      (range != null ? 1 : 0) +
                      (activeLabel != null ? 1 : 0);
                  final filters = OutlinedButton.icon(
                    onPressed: _openFilters,
                    icon: Icon(
                      Icons.tune_rounded,
                      size: 18,
                      color: count > 0 ? K.green : K.muted,
                    ),
                    label: Text(count > 0 ? 'Filters · $count' : 'Filters'),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 14),
                    ),
                  );
                  if (constraints.maxWidth < 300 ||
                      MediaQuery.textScalerOf(context).scale(14) > 19) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [search, const SizedBox(height: 8), filters],
                    );
                  }
                  return Row(
                    children: [
                      Expanded(child: search),
                      const SizedBox(width: 8),
                      filters,
                    ],
                  );
                },
              ),
              if (filteredAccount != null ||
                  range != null ||
                  _reviewOnly ||
                  activeLabel != null ||
                  _oldestFirst) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (filteredAccount != null)
                      InputChip(
                        label: Text(
                          filteredAccount.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        deleteButtonTooltipMessage: 'Remove account filter',
                        onDeleted: () => setState(() => account = null),
                      ),
                    if (range case final dates?)
                      InputChip(
                        label: Text(
                          '${dayMonth(dates.start)} – ${dayMonth(dates.end)}',
                        ),
                        deleteButtonTooltipMessage: 'Remove date filter',
                        onDeleted: () => setState(() => range = null),
                      ),
                    if (activeLabel != null)
                      InputChip(
                        label: Text(
                          activeLabel,
                          overflow: TextOverflow.ellipsis,
                        ),
                        deleteButtonTooltipMessage: 'Remove label filter',
                        onDeleted: () => setState(() => _label = null),
                      ),
                    if (_oldestFirst)
                      InputChip(
                        label: const Text('Oldest first'),
                        deleteButtonTooltipMessage: 'Restore newest first',
                        onDeleted: () => setState(() => _oldestFirst = false),
                      ),
                    if (_reviewOnly)
                      InputChip(
                        label: const Text('Needs review'),
                        deleteButtonTooltipMessage:
                            'Remove needs review filter',
                        onDeleted: () => setState(() => _reviewOnly = false),
                      ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                children: [
                  Text(
                    '${list.length} transaction${list.length == 1 ? '' : 's'}',
                    style: K.label,
                  ),
                  Text('Amounts in INR', style: K.small),
                ],
              ),
              const SizedBox(height: 10),
              if (list.isNotEmpty || selecting)
                Wrap(
                  children: [
                    TextButton(
                      onPressed: () => setState(() {
                        selecting = !selecting;
                        selected.clear();
                      }),
                      child: Text(
                        selecting ? 'Cancel selection' : 'Select records',
                      ),
                    ),
                    if (selecting)
                      TextButton(
                        onPressed:
                            list.where((t) => selected.contains(t.id)).isEmpty
                            ? null
                            : () async {
                                var category = '';
                                String? categoryError;
                                final v = await showDialog<String>(
                                  context: context,
                                  builder: (c) => StatefulBuilder(
                                    builder: (c, setDialog) => AlertDialog(
                                      title: const Text('Assign category'),
                                      scrollable: true,
                                      content: TextField(
                                        autofocus: true,
                                        decoration: InputDecoration(
                                          labelText: 'Category',
                                          errorText: categoryError,
                                        ),
                                        textCapitalization:
                                            TextCapitalization.sentences,
                                        onChanged: (s) {
                                          category = s.trim();
                                          if (categoryError != null) {
                                            setDialog(
                                              () => categoryError = null,
                                            );
                                          }
                                        },
                                      ),
                                      actions: [
                                        TextButton(
                                          onPressed: () => Navigator.pop(c),
                                          child: const Text('Cancel'),
                                        ),
                                        FilledButton(
                                          onPressed: () {
                                            if (category.isEmpty) {
                                              setDialog(
                                                () => categoryError =
                                                    'Enter a category',
                                              );
                                              return;
                                            }
                                            Navigator.pop(c, category);
                                          },
                                          child: const Text('Apply'),
                                        ),
                                      ],
                                    ),
                                  ),
                                );
                                if (v == null || !mounted) return;
                                for (final t in list.where(
                                  (t) => selected.contains(t.id),
                                )) {
                                  app.revise(t, t.revised(category: v));
                                }
                                setState(() {
                                  selected.clear();
                                  selecting = false;
                                });
                              },
                        child: Text(
                          'Categorize (${list.where((t) => selected.contains(t.id)).length})',
                        ),
                      ),
                  ],
                ),
              if (list.isEmpty) ...[
                if (app.transactions.isEmpty) ...[
                  const EmptyState(
                    title: 'No transactions yet',
                    message:
                        'Add an expense, income or transfer to get started.',
                    icon: Icons.receipt_long_outlined,
                  ),
                  TextButton.icon(
                    onPressed: widget.onAdd ?? () => showAddSheet(context),
                    icon: const Icon(Icons.add_rounded),
                    label: const Text('Add a transaction'),
                  ),
                ] else ...[
                  const EmptyState(
                    title: 'No matching transactions',
                    message: 'Try a different search or clear your filters.',
                    icon: Icons.search_off_rounded,
                  ),
                  TextButton(
                    onPressed: () => setState(() {
                      _search.clear();
                      _query = '';
                      _kind = 'All';
                      _reviewOnly = false;
                      account = null;
                      range = null;
                      _label = null;
                      _oldestFirst = false;
                    }),
                    child: const Text('Clear search and filters'),
                  ),
                ],
              ],
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.symmetric(horizontal: 20),
          sliver: SliverList.builder(
            itemCount: list.length,
            itemBuilder: (context, i) {
              final record = list[i];
              final date = record.date.toLocal();
              final firstOfDay =
                  i == 0 ||
                  !DateUtils.isSameDay(list[i - 1].date.toLocal(), date);
              final lastOfDay =
                  i == list.length - 1 ||
                  !DateUtils.isSameDay(list[i + 1].date.toLocal(), date);
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (firstOfDay)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
                      child: Eyebrow(dayMonth(date)),
                    ),
                  Material(
                    color: K.surface,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.vertical(
                        top: Radius.circular(firstOfDay ? K.radius : 0),
                        bottom: Radius.circular(lastOfDay ? K.radius : 0),
                      ),
                      side: const BorderSide(color: K.border),
                    ),
                    clipBehavior: Clip.antiAlias,
                    child: selecting
                        ? CheckboxListTile(
                            title: Text(record.title),
                            value: selected.contains(record.id),
                            onChanged: (checked) => setState(() {
                              if (checked == true) {
                                selected.add(record.id);
                              } else {
                                selected.remove(record.id);
                              }
                            }),
                          )
                        : TxRow(record, showDivider: false),
                  ),
                ],
              );
            },
          ),
        ),
        const SliverPadding(
          padding: EdgeInsets.fromLTRB(20, 28, 20, 92),
          sliver: SliverToBoxAdapter(child: DemoFooter()),
        ),
      ],
    );
  }
}
