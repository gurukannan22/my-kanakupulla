import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../common/add_action.dart';
import '../common/book_scope.dart';
import '../common/chosen_account.dart';
import '../common/control_animation.dart';
import '../common/keyboard_motion.dart';
import '../common/page_tint.dart';
import '../common/press_scale.dart';
import '../common/push_page.dart';
import '../common/thumb_bar.dart';
import '../screens/add_sheet/add_sheet.dart';
import '../screens/home/home_screen.dart';
import '../screens/explore/find_screen.dart';
import '../screens/more/more_screen.dart';
import '../screens/online_couple/together_tab.dart';
import '../screens/planner/plan_hub.dart';
import '../screens/transactions/transactions_screen.dart';
import '../theme.dart';
import 'capture_request_opener.dart';
import 'first_setup_opener.dart';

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

  Widget _bodyFor(int index) => switch (index) {
    0 => HomeScreen(onTab: _go, onAdd: () => showAddSheet(context)),
    1 => const TransactionsScreen(),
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
    final chosenId = ref.watch(chosenAccountProvider);
    final (all, account) = ref.watch(
      bookStateProvider.select((book) {
        final app = book.controller;
        final chosen = chosenAccount(app, chosenId);
        return (
          allAccountsColor(app),
          chosen == null ? null : accountPageColor(app, chosen),
        );
      }),
    );
    Color tintOf(int tab) => switch (tab) {
      0 || 1 => account ?? all,
      3 => PageTint.together,
      _ => PageTint.slate,
    };
    final shell = PopScope(
      canPop: _tab == 0 && account == null,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        if (_tab == 1 && ref.read(pickingRecordsProvider)) {
          ref.read(pickingRecordsProvider.notifier).set(false);
          return;
        }
        if (_tab != 0) {
          _go(0);
        } else {
          ref.read(chosenAccountProvider.notifier).choose(null);
        }
      },
      child: Scaffold(
        body: ClipRect(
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
                          child: HiddenHold(
                            hidden: _tab != i,
                            child: RepaintBoundary(
                              child: PageTint.scope(
                                color: tintOf(i),
                                child: _bodyFor(i),
                              ),
                            ),
                          ),
                        ),
                      )
                    else
                      const SizedBox.shrink(),
                ],
              ),
            ),
          ),
        ),
        bottomNavigationBar: PageTint.scope(
          color: tintOf(_tab),
          child: _BottomBar(
            // Records has its own search beside Add.
            showFind: _tab != 1,
            onAdd: () => showAddSheet(
              context,
              planFirst: _tab == 2,
              sharedNearby: _tab == 3,
              accountId: _tab == 0 ? ref.read(chosenAccountProvider) : null,
            ),
            selectedIndex: _tab,
            onDestinationSelected: _go,
            animationDuration: _reducedMotion ? Duration.zero : kSnapDuration,
            destinations: [
              for (final (i, pair) in const [
                (Icons.home_outlined, Icons.home_rounded),
                (Icons.receipt_long_outlined, Icons.receipt_long_rounded),
                (Icons.flag_outlined, Icons.flag_rounded),
                (Icons.people_outline, Icons.people_rounded),
                (Icons.menu_rounded, Icons.menu_rounded),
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
        ),
      ),
    );
    return CaptureRequestOpener(child: FirstSetupOpener(child: shell));
  }
}

/// What stays under the thumb on every tab: finding any feature, adding, and
/// the five tabs. It never moves while a page scrolls.
class _BottomBar extends StatelessWidget {
  const _BottomBar({
    required this.showFind,
    required this.selectedIndex,
    required this.onDestinationSelected,
    required this.animationDuration,
    required this.destinations,
    required this.onAdd,
  });
  final bool showFind;
  final int selectedIndex;
  final ValueChanged<int> onDestinationSelected;
  final Duration animationDuration;
  final List<Widget> destinations;
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (showFind) _FindBar(onAdd: onAdd),
      KeyboardFree(
        behind: true,
        child: RepaintBoundary(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: K.canvas,
              border: Border(top: BorderSide(color: K.divider)),
            ),
            child: LayoutBuilder(
              builder: (context, box) {
                // The longest label, "Together", sets the size: it follows
                // large text only as far as its fifth of the screen allows.
                final slot = box.maxWidth / destinations.length;
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final size = math.min(12.5 * scale, slot / 4.6);
                return MediaQuery.withNoTextScaling(
                  child: NavigationBar(
                    selectedIndex: selectedIndex,
                    onDestinationSelected: onDestinationSelected,
                    animationDuration: animationDuration,
                    labelTextStyle: WidgetStateProperty.resolveWith((s) {
                      final on = s.contains(WidgetState.selected);
                      return TextStyle(
                        fontFamily: K.font,
                        fontSize: size,
                        height: 1.1,
                        fontWeight: on ? FontWeight.w600 : FontWeight.w500,
                        color: on ? context.tintInk : K.muted,
                      );
                    }),
                    destinations: destinations,
                  ),
                );
              },
            ),
          ),
        ),
      ),
    ],
  );
}

/// Find and Add, above the tabs. It reads the screen's padding by itself, so
/// a moving keyboard never rebuilds the tabs below it.
class _FindBar extends StatelessWidget {
  const _FindBar({required this.onAdd});
  final VoidCallback onAdd;

  @override
  Widget build(BuildContext context) => MediaQuery.removePadding(
    context: context,
    removeBottom: true,
    child: ThumbZone(
      child: Row(
        children: [
          const Expanded(child: FindField()),
          const SizedBox(width: K.s2),
          AddAction(label: 'Add', tooltip: 'Add record', onPressed: onAdd),
        ],
      ),
    ),
  );
}

/// Looks like a search field and opens All features with the keyboard up.
class FindField extends StatelessWidget {
  const FindField({super.key});

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: 'Find a feature or setting',
    excludeSemantics: true,
    child: Material(
      color: K.soft,
      borderRadius: BorderRadius.circular(K.rSm),
      clipBehavior: Clip.antiAlias,
      child: PressInk(
        onTap: () => pushPage(context, const FindScreen(typing: true)),
        child: Container(
          constraints: const BoxConstraints(minHeight: AddAction.size),
          // In line with the icon and text of a real [ThumbSearch].
          padding: const EdgeInsets.symmetric(horizontal: K.s3),
          child: Row(
            children: [
              Icon(Icons.search_rounded, color: K.muted),
              const SizedBox(width: K.s3),
              Expanded(
                child: Text(
                  'Find any feature',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: K.title.copyWith(
                    fontWeight: FontWeight.w400,
                    color: K.muted,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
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
