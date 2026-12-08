import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import '../common/book_scope.dart';
import '../common/brand.dart';
import '../screens/add_sheet/add_sheet.dart';
import '../screens/home/home_screen.dart';
import '../screens/import_review/import_review.dart';
import '../screens/more/more_screen.dart';
import '../screens/planner/plan_hub.dart';
import '../screens/online_couple/together_tab.dart';
import '../screens/transactions/transactions_screen.dart';
import '../theme.dart';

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

const _shellTitles = ['Home', 'Records', 'Plan', 'Together', 'More'];

class _ShellState extends ConsumerState<Shell>
    with SingleTickerProviderStateMixin {
  int _tab = 0;
  bool _reducedMotion = false;
  final _visited = <int>{0};
  late final _tabMotion = AnimationController(vsync: this, value: 1);
  Animation<Offset> _tabOffset = const AlwaysStoppedAnimation(Offset.zero);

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
    2 => const PlanHub(),
    3 => const TogetherTab(),
    _ => const MoreScreen(),
  };

  @override
  void dispose() {
    _tabMotion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final pending = app.pendingReviewCount;
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_tab != 0) {
          _go(0);
        }
      },
      child: Scaffold(
        appBar: AppBar(
          title: _tab == 0
              ? const Brand(iconSize: 26, fontSize: 20)
              : Text(_shellTitles[_tab]),
          actions: [
            IconButton(
              tooltip: pending > 0
                  ? 'Notifications, $pending to review'
                  : 'Notifications',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const ImportReview(sms: true)),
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
                    for (var i = 0; i < _shellTitles.length; i++)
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
          ],
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _go,
          destinations: [
            for (final (i, icon) in const [
              Icons.home_outlined, Icons.receipt_long_outlined,
              Icons.event_note_outlined, Icons.people_outline, Icons.more_horiz,
            ].indexed)
              NavigationDestination(icon: Icon(icon), label: _shellTitles[i]),
          ],
        ),
        floatingActionButton: _tab > 1 ? null : FloatingActionButton(
          tooltip: 'Add transaction',
          onPressed: () => showAddSheet(context),
          child: const Icon(Icons.add_rounded, size: 30),
        ),
      ),
    );
  }
}
