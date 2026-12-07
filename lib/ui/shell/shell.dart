import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../../domain/planner.dart';
import '../common/book_scope.dart';
import '../common/appearance_picker.dart';
import '../screens/accounts/accounts_screen.dart';
import '../screens/add_goal/add_goal_screen.dart';
import '../screens/add_sheet/add_sheet.dart';
import '../screens/budgets/budgets_screen.dart';
import '../screens/couple/couple_mode_screen.dart';
import '../screens/debts/debts_screen.dart';
import '../screens/entry_form/entry_form_screen.dart';
import '../screens/entry_form/transaction_template_picker.dart';
import '../screens/goals/goals_screen.dart';
import '../screens/home/home_screen.dart';
import '../screens/more/more_screen.dart';
import '../screens/planner/planner_screen.dart';
import '../screens/reports/reports_screen.dart';
import '../screens/review/review_screen.dart';
import '../screens/settings/settings_screen.dart';
import '../screens/statement_review/statement_review_screen.dart';
import '../screens/transactions/transactions_screen.dart';
import '../theme.dart';

part 'wallet_menu.dart';

// Critically damped: quick acceleration without elastic overshoot at screen edges.
final _shellSpring = SpringDescription.withDampingRatio(
  mass: 1,
  stiffness: 2800,
);

SpringSimulation _newShellSpring() => SpringSimulation(
  _shellSpring,
  0,
  1,
  0,
  tolerance: const Tolerance(distance: .001, velocity: .05),
  snapToEnd: true,
);

class Shell extends ConsumerStatefulWidget {
  const Shell({super.key});
  @override
  ConsumerState<Shell> createState() => _ShellState();
}

const _shellTitles = ['Home', 'Records', 'Goals', 'Others'];

class _ShellState extends ConsumerState<Shell>
    with SingleTickerProviderStateMixin {
  int _tab = 0;
  bool _reducedMotion = false;
  final _visited = <int>{0};
  late final _tabMotion = AnimationController(vsync: this, value: 1);
  Animation<Offset> _tabOffset = const AlwaysStoppedAnimation(Offset.zero);
  bool _quickAddOpen = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _reducedMotion = MediaQuery.disableAnimationsOf(context);
    if (_reducedMotion) _tabMotion.value = 1;
  }

  void _go(int i) {
    if (_tab == i) return;
    HapticFeedback.selectionClick();
    FocusManager.instance.primaryFocus?.unfocus();
    final towardEnd = i > _tab;
    final isLtr = Directionality.of(context) == TextDirection.ltr;
    setState(() {
      _tab = i;
      _visited.add(i);
      _quickAddOpen = false;
      _tabOffset = _reducedMotion
          ? const AlwaysStoppedAnimation(Offset.zero)
          : _tabMotion.drive(
              Tween(
                begin: Offset(towardEnd == isLtr ? .022 : -.022, 0),
                end: Offset.zero,
              ),
            );
    });
    if (_reducedMotion) {
      _tabMotion.value = 1;
    } else {
      _tabMotion.animateWith(_newShellSpring());
    }
  }

  Widget _bodyFor(int index) => switch (index) {
    0 => HomeScreen(onTab: _go, onAdd: () => showAddSheet(context)),
    1 => TransactionsScreen(onAdd: () => showAddSheet(context)),
    2 => const GoalsScreen(),
    _ => const MoreScreen(),
  };

  /// Dark navy pill used by the speed-dial above the add button.
  Widget _quickAction(
    String label,
    IconData icon,
    Tone tone,
    VoidCallback open,
  ) => Padding(
    padding: const EdgeInsets.only(bottom: 12, right: 6),
    child: Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: () {
          HapticFeedback.selectionClick();
          setState(() => _quickAddOpen = false);
          open();
        },
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Material(
                color: K.surface,
                elevation: 2,
                shape: const StadiumBorder(),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: K.body.copyWith(
                      color: K.text,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 12),
            Material(
              color: tone.bg,
              elevation: 3,
              shape: CircleBorder(
                side: BorderSide(color: tone.fg.withValues(alpha: .25)),
              ),
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(icon, color: tone.fg, size: 22),
              ),
            ),
          ],
        ),
      ),
    ),
  );

  @override
  void dispose() {
    _tabMotion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final template = app.items
        .where((item) => item.type == PlanType.template && item.amount > 0)
        .firstOrNull;
    final pending = app.pendingReviewCount;
    return PopScope(
      canPop: _tab == 0 && !_quickAddOpen,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_quickAddOpen) {
          setState(() => _quickAddOpen = false);
        } else if (_tab != 0) {
          _go(0);
        }
      },
      child: Scaffold(
        drawer: _WalletMenu(selected: _tab, onTab: _go),
        appBar: AppBar(
          title: Text(_shellTitles[_tab]),
          leading: Builder(
            builder: (context) => IconButton(
              tooltip: 'Open menu',
              icon: const Icon(Icons.menu_rounded),
              onPressed: () => Scaffold.of(context).openDrawer(),
            ),
          ),
          actions: [
            IconButton(
              tooltip: pending > 0
                  ? 'Notifications, $pending to review'
                  : 'Notifications',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ReviewScreen()),
              ),
              icon: Badge(
                isLabelVisible: pending > 0,
                smallSize: 8,
                backgroundColor: K.destructive,
                child: const Icon(Icons.notifications_none_rounded),
              ),
            ),
            const SizedBox(width: 4),
          ],
        ),
        body: Stack(
          fit: StackFit.expand,
          children: [
            ClipRect(
              child: SlideTransition(
                key: const ValueKey('shell-tab-slide'),
                position: _reducedMotion
                    ? const AlwaysStoppedAnimation(Offset.zero)
                    : _tabOffset,
                child: IndexedStack(
                  index: _tab,
                  sizing: StackFit.expand,
                  children: [
                    for (var i = 0; i < 4; i++)
                      if (_visited.contains(i))
                        TickerMode(
                          enabled: _tab == i,
                          child: ExcludeFocus(
                            excluding: _tab != i,
                            child: RepaintBoundary(child: _bodyFor(i)),
                          ),
                        )
                      else
                        const SizedBox.shrink(),
                  ],
                ),
              ),
            ),
            if (_quickAddOpen)
              ModalBarrier(
                color: Colors.black54,
                dismissible: true,
                semanticsLabel: 'Close quick actions',
                onDismiss: () => setState(() => _quickAddOpen = false),
              ),
          ],
        ),
        onDrawerChanged: (open) {
          if (open && _quickAddOpen) setState(() => _quickAddOpen = false);
        },
        floatingActionButton: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            if (_quickAddOpen) ...[
              if (template != null)
                _quickAction(
                  'Template: ${template.title}',
                  Icons.bookmark_outline,
                  K.sand,
                  () => openTransactionComposer(context, template: template),
                )
              else
                _quickAction(
                  'Templates',
                  Icons.bookmarks_outlined,
                  K.sand,
                  () async {
                    final picked = await chooseTransactionTemplate(
                      context,
                      ref,
                    );
                    if (context.mounted && picked != null) {
                      await openTransactionComposer(context, template: picked);
                    }
                  },
                ),
              if (!app.together)
                _quickAction(
                  'Transfer',
                  Icons.swap_horiz,
                  K.blue,
                  () => openTransactionComposer(context, transfer: true),
                ),
              _quickAction(
                'New record',
                Icons.edit_note,
                K.sage,
                () => openTransactionComposer(context),
              ),
              _quickAction(
                'More add options',
                Icons.apps,
                K.lilac,
                () => showAddSheet(context),
              ),
            ],
            SizedBox(
              width: 60,
              height: 60,
              child: FloatingActionButton(
                tooltip: _tab == 2 && !_quickAddOpen
                    ? 'Add goal'
                    : _quickAddOpen
                    ? 'Close quick actions'
                    : 'Add transaction',
                onPressed: () {
                  HapticFeedback.selectionClick();
                  if (_tab == 2 && !_quickAddOpen) {
                    openAddGoal(context);
                    return;
                  }
                  setState(() => _quickAddOpen = !_quickAddOpen);
                },
                child: AnimatedRotation(
                  turns: _quickAddOpen ? .125 : 0,
                  duration: MediaQuery.disableAnimationsOf(context)
                      ? Duration.zero
                      : const Duration(milliseconds: 180),
                  child: const Icon(Icons.add_rounded, size: 30),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
