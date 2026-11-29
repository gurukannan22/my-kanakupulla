import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../../domain/ledger.dart';
import '../components.dart';
import '../theme.dart';
import '../widgets.dart';
import 'home.dart';

class TransactionsScreen extends StatefulWidget {
  const TransactionsScreen({super.key});
  @override
  State<TransactionsScreen> createState() => _TransactionsScreenState();
}

class _TransactionsScreenState extends State<TransactionsScreen> {
  String _kind = 'All';
  String _query = '';
  bool _reviewOnly = false;

  Future<void> _openFilters() async {
    final result = await showModalBottomSheet<bool>(
      context: context,
      builder: (context) {
        var review = _reviewOnly;
        return StatefulBuilder(
          builder: (context, setSheet) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text('Filters', style: K.h2),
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
    if (result != null) setState(() => _reviewOnly = result);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final q = _query.trim().toLowerCase();
    final list = app.transactions.where((t) {
      if (_kind != 'All' && kindLabel(t.kind) != _kind) return false;
      if (_reviewOnly && t.status != RecordStatus.needsReview) return false;
      if (q.isEmpty) return true;
      return t.title.toLowerCase().contains(q) ||
          t.category.toLowerCase().contains(q);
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
          options: const ['All', 'Expense', 'Income', 'Transfer'],
          selected: _kind,
          onSelected: (v) => setState(() => _kind = v),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: TextField(
                onChanged: (v) => setState(() => _query = v),
                decoration: const InputDecoration(
                  hintText: 'Search transactions',
                  prefixIcon: Icon(Icons.search_rounded, size: 20),
                  isDense: true,
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: _openFilters,
              icon: Icon(
                Icons.tune_rounded,
                size: 18,
                color: _reviewOnly ? K.green : K.muted,
              ),
              label: Text(_reviewOnly ? 'Filters · 1' : 'Filters'),
              style: OutlinedButton.styleFrom(
                padding: const EdgeInsets.symmetric(horizontal: 14),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            Expanded(
              child: Text(
                '${list.length} transaction${list.length == 1 ? '' : 's'} · '
                '${monthYear(app.month)}',
                style: K.label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(width: 8),
            Text('Amounts in INR', style: K.small),
          ],
        ),
        const SizedBox(height: 10),
        if (list.isEmpty)
          const EmptyState(
            title: 'Nothing matches yet',
            message: 'Try a different word or clear the filters.',
            icon: Icons.search_off_rounded,
          )
        else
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
