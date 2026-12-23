import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../common/book_scope.dart';
import '../common/brand.dart';
import '../common/control_animation.dart';
import '../common/push_page.dart';
import '../screens/add_sheet/add_sheet.dart';
import '../screens/home/home_screen.dart';
import '../screens/import_review/import_review.dart';
import '../screens/more/more_screen.dart';
import '../screens/online_couple/together_tab.dart';
import '../screens/planner/plan_hub.dart';
import '../screens/transactions/transactions_screen.dart';
import '../theme.dart';
import 'capture_request_opener.dart';

SpringSimulation _newShellSpring() => SpringSimulation(
  shellSpring,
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
  bool _addShown = true;
  final _visited = <int>{0};
  late final _tabMotion = AnimationController(vsync: this, value: 1);
  Animation<Offset> _tabOffset = const AlwaysStoppedAnimation(Offset.zero);
  Animation<double> _tabFade = const AlwaysStoppedAnimation(1.0);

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
      _addShown = true;
      _visited.add(i);
      if (_reducedMotion) {
        _tabOffset = const AlwaysStoppedAnimation(Offset.zero);
        _tabFade = const AlwaysStoppedAnimation(1.0);
      } else {
        _tabOffset = _tabMotion.drive(
          Tween(
            begin: Offset(towardEnd == isLtr ? .032 : -.032, 0),
            end: Offset.zero,
          ),
        );
        _tabFade = _tabMotion.drive(Tween(begin: .9, end: 1.0));
      }
    });
    if (_reducedMotion) {
      _tabMotion.value = 1;
    } else {
      _tabMotion.animateWith(_newShellSpring());
    }
  }

  /// The add button steps aside while reading down a list, so it never covers
  /// an amount, and is back on the first scroll up.
  bool _onScroll(UserScrollNotification scroll) {
    if (scroll.metrics.axis != Axis.vertical) return false;
    final show = switch (scroll.direction) {
      // Sent before the list moves, so look at what is left to scroll.
      ScrollDirection.reverse => _addShown && scroll.metrics.extentAfter <= 0,
      ScrollDirection.forward => true,
      ScrollDirection.idle => _addShown || scroll.metrics.extentBefore <= 0,
    };
    if (show != _addShown) setState(() => _addShown = show);
    return false;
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
    final pending = ref.watch(
      bookStateProvider.select((book) => book.controller.pendingReviewCount),
    );
    final shell = PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_tab != 0) _go(0);
      },
      child: Scaffold(
        appBar: AppBar(
          title: SnappySwitcher(
            child: _tab == 0
                ? const Brand(
                    key: ValueKey('brand'),
                    iconSize: 26,
                    fontSize: 20,
                  )
                : Text(_shellTitles[_tab], key: ValueKey(_tab)),
          ),
          actions: [
            IconButton(
              tooltip: pending > 0
                  ? 'Notifications, $pending to review'
                  : 'Notifications',
              onPressed: () => pushPage(context, const ImportReview(sms: true)),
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
        body: NotificationListener<UserScrollNotification>(
          onNotification: _onScroll,
          child: ClipRect(
            child: SlideTransition(
              key: const ValueKey('shell-tab-slide'),
              position: _reducedMotion
                  ? const AlwaysStoppedAnimation(Offset.zero)
                  : _tabOffset,
              child: FadeTransition(
                opacity: _reducedMotion
                    ? const AlwaysStoppedAnimation(1.0)
                    : _tabFade,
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
          ),
        ),
        bottomNavigationBar: NavigationBar(
          selectedIndex: _tab,
          onDestinationSelected: _go,
          animationDuration: _reducedMotion ? Duration.zero : kSnapDuration,
          destinations: [
            for (final (i, pair) in const [
              (Icons.home_outlined, Icons.home_rounded),
              (Icons.receipt_long_outlined, Icons.receipt_long_rounded),
              (Icons.event_note_outlined, Icons.event_note_rounded),
              (Icons.people_outline, Icons.people_rounded),
              (Icons.more_horiz, Icons.more_horiz_rounded),
            ].indexed)
              NavigationDestination(
                icon: Icon(pair.$1),
                selectedIcon: _NavPop(
                  animate: _visited.length > 1,
                  child: Icon(pair.$2),
                ),
                label: _shellTitles[i],
              ),
          ],
        ),
        floatingActionButton: AnimatedSwitcher(
          duration: _reducedMotion ? Duration.zero : kSnapDuration,
          reverseDuration: _reducedMotion ? Duration.zero : kFastDuration,
          switchInCurve: kSpringCurve,
          switchOutCurve: kExitCurve,
          transitionBuilder: (child, animation) => _reducedMotion
              ? child
              : ScaleTransition(
                  scale: animation.drive(Tween(begin: .86, end: 1)),
                  child: FadeTransition(opacity: animation, child: child),
                ),
          child: _tab > 1 || !_addShown
              ? const SizedBox.shrink(key: ValueKey('shell-fab-hidden'))
              : FloatingActionButton(
                  key: const ValueKey('shell-fab-visible'),
                  tooltip: 'Add record',
                  onPressed: () {
                    HapticFeedback.lightImpact();
                    showAddSheet(context);
                  },
                  child: const Icon(Icons.add_rounded, size: 30),
                ),
        ),
      ),
    );
    return CaptureRequestOpener(child: shell);
  }
}

/// The chosen tab's filled icon springs up as it replaces the outline.
class _NavPop extends StatelessWidget {
  const _NavPop({required this.animate, required this.child});

  /// Off on launch, when no tab has been chosen yet.
  final bool animate;
  final Widget child;

  @override
  Widget build(BuildContext context) => SpringValue(
    value: 1,
    from: animate ? .8 : 1,
    spring: releaseSpring,
    builder: (context, v, child) => Transform.scale(scale: v, child: child),
    child: child,
  );
}
