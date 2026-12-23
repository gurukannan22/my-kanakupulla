import 'package:flutter/material.dart';

import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/debt.dart';
import '../../../domain/lists.dart';
import '../../common/adaptive_pair.dart';
import '../../common/book_scope.dart';
import '../../common/full_date.dart';
import '../../common/k_card.dart';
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

part 'debt_list.dart';
part 'dial_pill.dart';

class DebtsScreen extends ConsumerStatefulWidget {
  const DebtsScreen({super.key});

  @override
  ConsumerState<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends ConsumerState<DebtsScreen> {
  bool _menuOpen = false;
  bool _searching = false;
  String _query = '';

  Future<void> _start(DebtKind kind) async {
    setState(() => _menuOpen = false);
    await Navigator.of(context).push(
      SnappyPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => DebtRecordStep(kind: kind),
      ),
    );
  }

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
    void delete(Debt d) => deleteDebtFlow(context, app, d);

    return PopScope(
      canPop: !_menuOpen,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) setState(() => _menuOpen = false);
      },
      child: DefaultTabController(
        length: 2,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Scaffold(
              backgroundColor: K.canvas,
              appBar: AppBar(
                backgroundColor: K.appBar,
                foregroundColor: K.text,
                surfaceTintColor: Colors.transparent,
                scrolledUnderElevation: 0,
                title: _searching
                    ? TextField(
                        autofocus: true,
                        style: K.title,
                        cursorColor: K.button,
                        decoration: InputDecoration(
                          hintText: 'Search by name or note',
                          hintStyle: K.body.copyWith(color: K.faint),
                          border: InputBorder.none,
                          enabledBorder: InputBorder.none,
                          focusedBorder: InputBorder.none,
                          filled: false,
                        ),
                        onChanged: (v) =>
                            setState(() => _query = v.trim().toLowerCase()),
                      )
                    : const Text('Debts'),
                actions: [
                  if (!app.together)
                    IconButton(
                      tooltip: 'Gold loans',
                      onPressed: () => Navigator.push(
                        context,
                        SnappyPageRoute<void>(
                          builder: (_) => const GoldLoansScreen(),
                        ),
                      ),
                      icon: const Icon(Icons.diamond_outlined),
                    ),
                  IconButton(
                    tooltip: _searching ? 'Close search' : 'Search debts',
                    icon: Icon(_searching ? Icons.close : Icons.search),
                    onPressed: () => setState(() {
                      _searching = !_searching;
                      _query = '';
                    }),
                  ),
                ],
                bottom: TabBar(
                  indicatorColor: K.button,
                  labelColor: K.text,
                  unselectedLabelColor: K.muted,
                  dividerColor: K.divider,
                  tabs: [
                    Tab(text: 'Active'),
                    Tab(text: 'Closed'),
                  ],
                ),
              ),
              // Kept in the Scaffold so messages with Undo stay clear of it.
              floatingActionButton: _AddDebtButton(
                open: false,
                onPressed: () => setState(() => _menuOpen = true),
              ),
              body: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
                    child: PressInk(
                      borderRadius: BorderRadius.circular(K.rMd),
                      onTap: () => pushPage(
                        context,
                        const ListsScreen(initialType: ListType.split),
                      ),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: K.surface,
                          borderRadius: BorderRadius.circular(K.rMd),
                          border: Border.all(color: K.border),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              Icons.receipt_long_outlined,
                              size: 18,
                              color: K.button,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                'Split expenses live in Lists',
                                style: K.bodyStrong,
                              ),
                            ),
                            Icon(
                              Icons.arrow_forward_rounded,
                              size: 18,
                              color: K.muted,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  Expanded(
                    child: TabBarView(
                      children: [
                        _DebtList(
                          debts: active,
                          emptyTitle: _query.isEmpty
                              ? 'Track what you lent and borrowed'
                              : 'No matching debts',
                          emptyBody: _query.isEmpty
                              ? 'Manage all your debts here. Tap the plus button to add the first one.'
                              : 'Try another name or note.',
                          onRepay: (d) => repayDebtDialog(context, app, d),
                          onForgive: (d) => forgiveDebtFlow(context, app, d),
                          onDelete: delete,
                          showBalance: app.showBalance,
                        ),
                        _DebtList(
                          debts: closed,
                          emptyTitle: 'No closed debts yet',
                          emptyBody:
                              'Repaid or forgiven debts will appear here.',
                          onRepay: null,
                          onForgive: null,
                          onDelete: delete,
                          showBalance: app.showBalance,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            if (_menuOpen) ...[
              Positioned.fill(
                child: GestureDetector(
                  onTap: () => setState(() => _menuOpen = false),
                  child: const ColoredBox(color: Color(0x99000000)),
                ),
              ),
              Positioned(
                right: 16,
                bottom: 16 + MediaQuery.paddingOf(context).bottom,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    _DialPill(
                      label: 'I Lent',
                      icon: Icons.upload_rounded,
                      onTap: () => _start(DebtKind.lent),
                    ),
                    const SizedBox(height: 14),
                    _DialPill(
                      label: 'I Borrowed',
                      icon: Icons.download_rounded,
                      onTap: () => _start(DebtKind.borrowed),
                    ),
                    const SizedBox(height: 18),
                    _AddDebtButton(
                      open: true,
                      onPressed: () => setState(() => _menuOpen = false),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
