import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/ledger.dart';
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
    final accounts = AppScope.of(context).accounts;
    var accountFilter = accounts.any((a) => a.id == account) ? account : null;
    var dates = range;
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
                  ListTile(
                    title: Text(
                      dates == null
                          ? 'All dates'
                          : '${dayMonth(dates!.start)} – ${dayMonth(dates!.end)}',
                    ),
                    trailing: IconButton(
                      tooltip: 'Clear dates',
                      onPressed: dates == null
                          ? null
                          : () => setSheet(() => dates = null),
                      icon: const Icon(Icons.clear),
                    ),
                    onTap: () async {
                      final r = await showDateRangePicker(
                        context: context,
                        firstDate: DateTime(1900),
                        lastDate: DateTime(2200),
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
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final q = _query.trim().toLowerCase();
    final filteredAccount = app.accounts
        .where((a) => a.id == account)
        .firstOrNull;
    final list = app.transactions.where((t) {
      if (_kind != 'All' && recordTypeLabel(t) != _kind) return false;
      if (_reviewOnly && t.status != RecordStatus.needsReview) return false;
      if (filteredAccount != null &&
          !t.postings.any((p) => p.accountId == filteredAccount.id)) {
        return false;
      }
      final date = DateUtils.dateOnly(t.date);
      if (range != null &&
          (date.isBefore(range!.start) || date.isAfter(range!.end))) {
        return false;
      }
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q) ||
          t.labels.any((l) => l.toLowerCase().contains(q));
    }).toList();
    final groups = <DateTime, List<LedgerTransaction>>{};
    for (final t in list) {
      groups
          .putIfAbsent(
            DateTime(t.date.year, t.date.month, t.date.day),
            () => [],
          )
          .add(t);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        const PageHeading(
          title: 'Your money, in motion.',
          subtitle: 'Every little in and out, all in one place.',
        ),
        const SizedBox(height: 22),
        const WorkspaceSwitch(),
        ChipRow(
          options: const ['All', 'Expense', 'Income', 'Transfer', 'Adjustment'],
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
                (range != null ? 1 : 0);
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
        if (filteredAccount != null || range != null || _reviewOnly) ...[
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
              if (_reviewOnly)
                InputChip(
                  label: const Text('Needs review'),
                  deleteButtonTooltipMessage: 'Remove needs review filter',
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
                child: Text(selecting ? 'Cancel selection' : 'Select records'),
              ),
              if (selecting)
                TextButton(
                  onPressed: list.where((t) => selected.contains(t.id)).isEmpty
                      ? null
                      : () async {
                          var category = '';
                          final v = await showDialog<String>(
                            context: context,
                            builder: (c) => AlertDialog(
                              title: const Text('Assign category'),
                              scrollable: true,
                              content: TextField(
                                decoration: const InputDecoration(
                                  labelText: 'Category',
                                ),
                                textCapitalization:
                                    TextCapitalization.sentences,
                                onChanged: (s) => category = s.trim(),
                              ),
                              actions: [
                                TextButton(
                                  onPressed: () => Navigator.pop(c),
                                  child: const Text('Cancel'),
                                ),
                                FilledButton(
                                  onPressed: () {
                                    if (category.isNotEmpty) {
                                      Navigator.pop(c, category);
                                    }
                                  },
                                  child: const Text('Apply'),
                                ),
                              ],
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
              message: 'Add an expense, income or transfer to get started.',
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
              }),
              child: const Text('Clear search and filters'),
            ),
          ],
        ] else
          for (final e in groups.entries) ...[
            Padding(
              padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
              child: Eyebrow(dayMonth(e.key)),
            ),
            KCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (i, t) in e.value.indexed)
                    if (selecting)
                      CheckboxListTile(
                        title: Text(t.title),
                        value: selected.contains(t.id),
                        onChanged: (v) => setState(() {
                          if (v == true) {
                            selected.add(t.id);
                          } else {
                            selected.remove(t.id);
                          }
                        }),
                      )
                    else
                      TxRow(t, showDivider: i < e.value.length - 1),
                ],
              ),
            ),
          ],
        const SizedBox(height: 28),
        const DemoFooter(),
      ],
    );
  }
}
