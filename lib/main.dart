import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_state.dart';
import 'data/device_session.dart';
import 'auth/auth_service.dart';
import 'supabase_config.dart';
import 'ui/screens/add_sheet.dart';
import 'ui/screens/budgets.dart';
import 'ui/screens/data_controls.dart';
import 'ui/screens/debts.dart';
import 'ui/screens/goals.dart';
import 'ui/screens/home.dart';
import 'ui/screens/more.dart';
import 'ui/screens/planner.dart';
import 'ui/screens/sign_in.dart';
import 'ui/screens/transactions.dart';
import 'domain/planner.dart';
import 'ui/theme.dart';
import 'ui/widgets.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await openKanakupulla());
}

Future<Widget> openKanakupulla({
  Future<void> Function()? initializeBackend,
}) async {
  try {
    if (initializeBackend != null) {
      await initializeBackend();
    } else {
      await Supabase.initialize(
        url: supabaseUrl,
        publishableKey: supabasePublishableKey,
      );
    }
  } catch (_) {
    // Do not touch the Supabase singleton if initialization never completed.
    return DeviceSession(
      key: const ValueKey('offline'),
      owner: 'offline',
      name: 'there',
      enableSync: false,
      builder: (controller) => FinanceApp(controller: controller),
    );
  }
  final auth = SupabaseAuthService();
  return StreamBuilder<void>(
    stream: auth.changes,
    builder: (context, snapshot) {
      final id = Supabase.instance.client.auth.currentUser?.id ?? 'offline';
      return DeviceSession(
        key: ValueKey(id),
        owner: id,
        name: (auth.displayName ?? '').trim().isEmpty
            ? 'there'
            : auth.displayName!.trim(),
        builder: (controller) => FinanceApp(auth: auth, controller: controller),
      );
    },
  );
}

class FinanceApp extends StatefulWidget {
  const FinanceApp({super.key, this.controller, this.auth});

  /// Sign-in provider. Null (as in tests) skips the sign-in screen.
  final AuthService? auth;

  /// Injected in tests; otherwise a fresh in-memory demo controller.
  final AppController? controller;

  @override
  State<FinanceApp> createState() => _FinanceAppState();
}

class _FinanceAppState extends State<FinanceApp> {
  late AppController _controller = widget.controller ?? AppController();
  late bool _ownsController = widget.controller == null;

  @override
  void didUpdateWidget(covariant FinanceApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      if (_ownsController) _controller.dispose();
      _controller = widget.controller ?? AppController();
      _ownsController = widget.controller == null;
    }
  }

  @override
  void dispose() {
    if (_ownsController) _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope(
      controller: _controller,
      child: MaterialApp(
        title: 'Kanakupulla',
        scrollBehavior: const FinanceScrollBehavior(),
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        home: widget.auth == null
            ? const Shell()
            : AuthGate(auth: widget.auth!, child: const Shell()),
      ),
    );
    final auth = widget.auth;
    return auth == null ? app : AuthScope(auth: auth, child: app);
  }
}

// Critically damped: quick acceleration without elastic overshoot at screen edges.
const _shellSpringTime = Duration(milliseconds: 190);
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

class _ShellSpringCurve extends Curve {
  const _ShellSpringCurve();

  static final SpringSimulation _simulation = _newShellSpring();

  @override
  double transformInternal(double t) =>
      _simulation.x(t * _shellSpringTime.inMilliseconds / 1000);
}

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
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
    2 => const GoalsScreen(),
    _ => const MoreScreen(),
  };

  @override
  void dispose() {
    _tabMotion.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final initial = app.profileName.trim().isNotEmpty
        ? app.profileName.trim()[0].toUpperCase()
        : '?';
    return PopScope(
      canPop: _tab == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _tab != 0) _go(0);
      },
      child: LiquidBackdrop(
        child: Scaffold(
          backgroundColor: Colors.transparent,
          extendBody: true,
          drawer: _AppDrawer(tab: _tab, onTab: _go),
          appBar: glassAppBar(
            titleSpacing: 12,
            title: const Brand(),
            actions: [
              IconButton(
                tooltip: app.showBalance ? 'Hide balances' : 'Show balances',
                onPressed: () {
                  HapticFeedback.selectionClick();
                  app.toggleBalance();
                },
                icon: Icon(
                  app.showBalance
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                  color: K.muted,
                ),
              ),
              Padding(
                padding: const EdgeInsets.only(right: 16, left: 2),
                child: Semantics(
                  button: true,
                  label: 'Profile and more',
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _go(3),
                    child: SizedBox.square(
                      dimension: 48,
                      child: Center(
                        child: CircleAvatar(
                          radius: 16,
                          backgroundColor: K.sage.bg,
                          child: Text(
                            initial,
                            style: TextStyle(
                              color: K.sage.fg,
                              fontWeight: FontWeight.w700,
                              fontSize: 13,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          body: Stack(
            children: [
              SafeArea(
                top: false,
                child: ClipRect(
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
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 44,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          K.canvas.withValues(alpha: 0),
                          K.canvas.withValues(alpha: 0.72),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
          bottomNavigationBar: _BottomNav(
            index: _tab,
            onTap: _go,
            onAdd: () => showAddSheet(context),
          ),
        ),
      ),
    );
  }
}

class _AppDrawer extends StatelessWidget {
  const _AppDrawer({required this.tab, required this.onTab});
  final int tab;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    final name = AppScope.of(context).profileName.trim();

    void openScreen(Widget screen) {
      HapticFeedback.selectionClick();
      final navigator = Navigator.of(context);
      navigator.pop();
      navigator.push(MaterialPageRoute<void>(builder: (_) => screen));
    }

    void selectTab(int index) {
      Navigator.pop(context);
      onTab(index);
    }

    Widget destination(
      IconData icon,
      String label,
      VoidCallback onTap, {
      bool selected = false,
    }) {
      return ListTile(
        leading: Icon(icon, size: 22),
        title: Text(label),
        titleTextStyle: K.h3,
        minTileHeight: 48,
        horizontalTitleGap: 14,
        contentPadding: const EdgeInsets.symmetric(horizontal: 14),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        iconColor: K.muted,
        selectedColor: K.navActive,
        selectedTileColor: K.sage.bg,
        selected: selected,
        onTap: onTap,
      );
    }

    return Drawer(
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      semanticLabel: 'Navigation menu',
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 16),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 4, 0, 12),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: K.sage.bg,
                    foregroundColor: K.sage.fg,
                    child: Text(
                      name.isEmpty ? '?' : name.characters.first.toUpperCase(),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name.isEmpty ? 'My Wallet' : name,
                          style: K.h3,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                        if (name.isNotEmpty) Text('My Wallet', style: K.label),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Close navigation menu',
                    icon: const Icon(Icons.close_rounded, color: K.muted),
                    onPressed: () => Navigator.pop(context),
                  ),
                ],
              ),
            ),
            const Divider(
              color: K.border,
              height: 16,
              indent: 12,
              endIndent: 12,
            ),
            destination(
              Icons.home_outlined,
              'Home',
              () => selectTab(0),
              selected: tab == 0,
            ),
            destination(
              Icons.receipt_long_outlined,
              'Activity',
              () => selectTab(1),
              selected: tab == 1,
            ),
            destination(
              Icons.account_balance_outlined,
              'Accounts',
              () => openScreen(const AccountsScreen()),
            ),
            const Divider(
              color: K.border,
              height: 16,
              indent: 12,
              endIndent: 12,
            ),
            destination(
              Icons.event_repeat_outlined,
              'Planned payments',
              () => openScreen(const PlannerScreen(PlanType.bill)),
            ),
            destination(
              Icons.account_balance_wallet_outlined,
              'Budgets',
              () => openScreen(const BudgetsScreen()),
            ),
            destination(
              Icons.flag_outlined,
              'Goals',
              () => selectTab(2),
              selected: tab == 2,
            ),
            destination(
              Icons.handshake_outlined,
              'Debts',
              () => openScreen(const DebtsScreen()),
            ),
            destination(
              Icons.insights_outlined,
              'Reports',
              () => openScreen(const ReportsScreen()),
            ),
            const Divider(
              color: K.border,
              height: 16,
              indent: 12,
              endIndent: 12,
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 6, 14, 4),
              child: Eyebrow('Planning tools'),
            ),
            for (final e in planLabels.entries.where(
              (e) => e.key != PlanType.bill,
            ))
              destination(
                planIcons[e.key]!,
                e.value,
                () => openScreen(PlannerScreen(e.key)),
              ),
            const Divider(
              color: K.border,
              height: 16,
              indent: 12,
              endIndent: 12,
            ),
            const Padding(
              padding: EdgeInsets.fromLTRB(14, 6, 14, 4),
              child: Eyebrow('Preferences'),
            ),
            destination(
              Icons.settings_outlined,
              'Settings & privacy',
              () => openScreen(const SettingsScreen()),
            ),
            destination(
              Icons.shield_outlined,
              'Data & Privacy',
              () => openScreen(const DataControls()),
            ),
          ],
        ),
      ),
    );
  }
}

class _BottomNav extends StatelessWidget {
  const _BottomNav({
    required this.index,
    required this.onTap,
    required this.onAdd,
  });
  final int index;
  final ValueChanged<int> onTap;
  final VoidCallback onAdd;

  static const _items = [
    (Icons.home_outlined, Icons.home_rounded, 'Home'),
    (Icons.receipt_long_outlined, Icons.receipt_long_rounded, 'Activity'),
    (Icons.flag_outlined, Icons.flag_rounded, 'Goals'),
    (Icons.grid_view_outlined, Icons.grid_view_rounded, 'More'),
  ];

  Widget _item(BuildContext context, int i) {
    final (icon, active, label) = _items[i];
    final selected = i == index;
    final duration = MediaQuery.disableAnimationsOf(context)
        ? Duration.zero
        : _shellSpringTime;
    return Expanded(
      child: Semantics(
        selected: selected,
        button: true,
        label: label,
        onTap: () => onTap(i),
        excludeSemantics: true,
        child: InkWell(
          onTap: () => onTap(i),
          borderRadius: BorderRadius.circular(12),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              AnimatedContainer(
                duration: duration,
                curve: const _ShellSpringCurve(),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: selected
                      ? const Color(0xffeff3e8)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(99),
                ),
                child: AnimatedScale(
                  scale: selected && duration != Duration.zero ? 1.10 : 1,
                  duration: duration,
                  curve: const _ShellSpringCurve(),
                  child: Icon(
                    selected ? active : icon,
                    size: 22,
                    color: selected ? K.navActive : K.navInactive,
                  ),
                ),
              ),
              const SizedBox(height: 3),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Text(
                    label,
                    maxLines: 1,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected ? K.navActive : K.navInactive,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(14, 4, 14, 10),
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(32),
          boxShadow: const [
            BoxShadow(
              color: Color(0x1813281d),
              blurRadius: 24,
              offset: Offset(0, 10),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(32),
          child: BackdropFilter(
            enabled:
                !MediaQuery.highContrastOf(context) &&
                !MediaQuery.disableAnimationsOf(context),
            filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
            child: Container(
              height:
                  66 +
                  (MediaQuery.textScalerOf(context).scale(11) - 11).clamp(
                    0,
                    22,
                  ),
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Colors.white.withValues(alpha: .91),
                    Colors.white.withValues(alpha: .82),
                  ],
                ),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.92),
                  width: 1.2,
                ),
              ),
              child: Row(
                children: [
                  _item(context, 0),
                  _item(context, 1),
                  Expanded(
                    child: Center(
                      child: GlassPress(
                        haptic: true,
                        onTap: onAdd,
                        child: Semantics(
                          button: true,
                          label: 'Add transaction',
                          onTap: onAdd,
                          excludeSemantics: true,
                          child: Material(
                            color: Colors.transparent,
                            borderRadius: BorderRadius.circular(99),
                            child: Ink(
                              decoration: BoxDecoration(
                                gradient: const LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Color(0xff2b7a57),
                                    Color(0xff185239),
                                  ],
                                ),
                                borderRadius: BorderRadius.circular(99),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.35),
                                  width: 1,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x4d1d6445),
                                    blurRadius: 12,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: InkWell(
                                onTap: () {
                                  HapticFeedback.lightImpact();
                                  onAdd();
                                },
                                borderRadius: BorderRadius.circular(99),
                                child: const SizedBox(
                                  width: 48,
                                  height: 48,
                                  child: Icon(
                                    Icons.add_rounded,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  _item(context, 2),
                  _item(context, 3),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
