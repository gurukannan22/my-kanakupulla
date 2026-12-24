import 'package:flutter/material.dart';

import '../../common/sub_page.dart';
import '../../common/segmented.dart';
import '../../common/section_title.dart';
import '../../common/person_circle.dart';
import '../../common/k_progress.dart';
import '../../common/header_block.dart';
import '../../common/empty_state.dart';
import '../explore/app_features.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/debt.dart';
import '../../../domain/lists.dart';
import '../../common/adaptive_pair.dart';
import '../../common/book_scope.dart';
import '../../common/full_date.dart';
import '../../common/menu_row.dart';
import '../../common/add_action.dart';
import '../../common/money_label.dart';
import '../../common/push_page.dart';
import '../../theme.dart';
import '../debt_record_step/debt_record_step.dart';
import '../debt_records/debt_records_page.dart';
import '../lists/lists_screen.dart';
import 'debt_actions.dart';
import 'repay_debt_dialog.dart';
import '../gold_loans/gold_loans_screen.dart';
import '../../common/press_scale.dart';
import '../../common/thumb_bar.dart';
import '../../common/page_tint.dart';

part 'debt_list.dart';

class DebtsScreen extends ConsumerStatefulWidget implements TintedPage {
  const DebtsScreen({super.key, this.adding = false});

  /// Asks for the new debt straight away.
  final bool adding;

  @override
  Color pageTint(BuildContext context) => AppFeature.debts.color;

  @override
  ConsumerState<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends ConsumerState<DebtsScreen> {
  bool _closed = false;
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  String _query = '';

  @override
  void initState() {
    super.initState();
    if (widget.adding) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _add();
      });
    }
  }

  void _add() => pushPage(
    context,
    const DebtRecordStep(kind: DebtKind.lent),
    fullscreenDialog: true,
  );

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    bool matches(Debt d) =>
        _query.isEmpty ||
        d.person.toLowerCase().contains(_query) ||
        d.note.toLowerCase().contains(_query);
    final active = app.debts.where((d) => !d.isClosed && matches(d)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final closed = app.debts.where((d) => d.isClosed && matches(d)).toList()
      ..sort(
        (a, b) => (b.closedDate ?? b.date).compareTo(a.closedDate ?? a.date),
      );
    int left(DebtKind kind) => app.debts
        .where((d) => !d.isClosed && d.kind == kind)
        .fold(0, (sum, d) => sum + d.remainingPaise);
    String shown(int paise) => app.showBalance ? money(paise) : K.masked;
    final list = _closed ? closed : active;

    return SubPage(
      title: 'Debts',
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeaderPair([
            ('To get back', shown(left(DebtKind.lent))),
            ('To pay back', shown(left(DebtKind.borrowed))),
          ]),
          const SizedBox(height: K.s4),
          Segmented<String>(
            options: {
              'active': 'Active',
              'closed': 'Closed',
              if (!app.together) 'gold': 'Gold loans',
            },
            value: _closed ? 'closed' : 'active',
            onChanged: (v) {
              if (v == 'gold') {
                pushPage(context, const GoldLoansScreen());
              } else {
                setState(() => _closed = v == 'closed');
              }
            },
          ),
        ],
      ),
      bottom: ThumbSearch(
        controller: _search,
        hint: 'Search debts',
        onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
      ),
      add: AddAction(label: 'Debt', tooltip: 'Add a debt', onPressed: _add),
      children: [
        if (list.isEmpty)
          _closed
              ? EmptyState(
                  icon: Icons.task_alt_rounded,
                  title: _query.isEmpty
                      ? 'No closed debts yet'
                      : 'No matching debts',
                  message: _query.isEmpty
                      ? 'Repaid or forgiven debts will appear here.'
                      : 'Try another name or note.',
                )
              : EmptyState(
                  icon: Icons.volunteer_activism,
                  title: _query.isEmpty
                      ? 'Track what you lent and borrowed'
                      : 'No matching debts',
                  message: _query.isEmpty
                      ? 'Manage all your debts here. Tap Debt below to add the first one.'
                      : 'Try another name or note.',
                ),
        for (final (kind, title) in [
          (DebtKind.lent, 'I Lent'),
          (DebtKind.borrowed, 'I Borrowed'),
        ])
          if (list.where((d) => d.kind == kind).toList() case final group
              when group.isNotEmpty) ...[
            SectionTitle(
              title,
              note: '${group.length} ${_closed ? 'closed' : 'active'}',
            ),
            for (final d in group)
              _DebtTile(
                d,
                showBalance: app.showBalance,
                onRepay: _closed
                    ? null
                    : () => repayDebtDialog(context, app, d),
              ),
            const SizedBox(height: K.s2),
          ],
        if (!_closed) ...[
          const SizedBox(height: K.s1),
          MenuRow(
            icon: AppFeature.lists.icon,
            color: AppFeature.lists.color,
            title: 'Split expenses live in Lists',
            onTap: () => pushPage(
              context,
              const ListsScreen(initialType: ListType.split),
            ),
          ),
        ],
      ],
    );
  }
}
