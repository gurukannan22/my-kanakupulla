import 'package:flutter/material.dart';

import 'data/bank_logo_cache.dart';

import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_state.dart';
import 'data/device_session.dart';
import 'auth/auth_service.dart';
import 'supabase_config.dart';
import 'domain/planner.dart';
import 'ui/screens/budgets.dart';
import 'ui/screens/couple.dart';
import 'ui/screens/create_forms.dart' show openAddGoal;
import 'ui/screens/debts.dart';
import 'ui/screens/planner.dart';
import 'ui/screens/review.dart';
import 'ui/screens/add_sheet.dart';
import 'ui/screens/goals.dart';
import 'ui/screens/home.dart';
import 'ui/screens/more.dart';
import 'ui/screens/sign_in.dart';
import 'ui/screens/transactions.dart';
import 'ui/theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  BankLogoCache.enable();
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

class _FinanceAppState extends State<FinanceApp> with WidgetsBindingObserver {
  late AppController _controller = widget.controller ?? AppController();
  late bool _ownsController = widget.controller == null;

  Brightness get _brightness => switch (_controller.appearance) {
    'light' => Brightness.light,
    'dark' => Brightness.dark,
    _ => WidgetsBinding.instance.platformDispatcher.platformBrightness,
  };

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _controller.addListener(_syncBrightness);
    K.light = _brightness == Brightness.light;
  }

  /// Design tokens are read statically, so a scheme change rebuilds every
  /// element in place (keeping state) once the tokens have switched.
  void _syncBrightness() {
    final light = _brightness == Brightness.light;
    if (light == K.light || !mounted) return;
    K.light = light;
    setState(() {});
    void visit(Element e) {
      e.markNeedsBuild();
      e.visitChildren(visit);
    }

    WidgetsBinding.instance.rootElement?.visitChildren(visit);
  }

  @override
  void didChangePlatformBrightness() => _syncBrightness();

  @override
  void didUpdateWidget(covariant FinanceApp oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.controller != oldWidget.controller) {
      _controller.removeListener(_syncBrightness);
      if (_ownsController) _controller.dispose();
      _controller = widget.controller ?? AppController();
      _ownsController = widget.controller == null;
      _controller.addListener(_syncBrightness);
      _syncBrightness();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller.removeListener(_syncBrightness);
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
        theme: buildTheme(K.light ? Brightness.light : Brightness.dark),
        themeAnimationDuration: Duration.zero,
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

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

const _shellTitles = ['Home', 'Records', 'Goals', 'Others'];

class _ShellState extends State<Shell> with SingleTickerProviderStateMixin {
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
    final app = AppScope.of(context);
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
                    final picked = await chooseTransactionTemplate(context);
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

/// Each drawer destination gets its own icon colour.
const _drawerIconColors = <String, Color>{
  'Home': Color(0xff6b9be8),
  'Accounts': Color(0xff4fc3a1),
  'Records': Color(0xffe8833a),
  'Investments': Color(0xff5cc46e),
  'Statistics': Color(0xffb784f0),
  'Planned payments': Color(0xff4fb6e8),
  'Budgets': Color(0xfff0b35c),
  'Debts': Color(0xffe8705a),
  'Goals': Color(0xffef6f9a),
  'Shopping lists': Color(0xffd98ae8),
  'Warranties': Color(0xff3fbfbf),
  'Group sharing': Color(0xfff07fb0),
  'Others': Color(0xffa8b4c4),
  'SMS review': Color(0xffe6c56c),
  'Import bank statement': Color(0xff8fb4f2),
  'Hide Amounts': Color(0xffc9a27a),
  'Appearance': Color(0xff9575cd),
  'Settings': Color(0xff9aa5b5),
};

class _WalletMenu extends StatelessWidget {
  const _WalletMenu({required this.selected, required this.onTab});

  final int selected;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final nav = Navigator.of(context);
    void page(Widget screen) {
      nav.pop();
      nav.push(MaterialPageRoute<void>(builder: (_) => screen));
    }

    Widget row(String title, IconData icon, VoidCallback onTap, {int? tab}) {
      final active = tab == selected;
      return Padding(
        padding: const EdgeInsets.only(right: 12),
        child: Material(
          color: active ? K.blue.bg : Colors.transparent,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.horizontal(right: Radius.circular(99)),
          ),
          child: InkWell(
            customBorder: const RoundedRectangleBorder(
              borderRadius: BorderRadius.horizontal(right: Radius.circular(99)),
            ),
            onTap: onTap,
            child: Semantics(
              button: true,
              selected: active,
              child: ConstrainedBox(
                constraints: const BoxConstraints(minHeight: 48),
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Icon(
                        icon,
                        size: 22,
                        color: _drawerIconColors[title] ?? K.muted,
                      ),
                      const SizedBox(width: 24),
                      Expanded(
                        child: Text(
                          title,
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: active
                                ? FontWeight.w600
                                : FontWeight.w500,
                            color: active ? K.button : K.text,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );
    }

    Widget tab(String title, IconData icon, int index) => row(title, icon, () {
      nav.pop();
      onTab(index);
    }, tab: index);

    final name = app.profileName.trim().isEmpty ? 'You' : app.profileName;
    return Drawer(
      semanticLabel: 'Navigation menu',
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.only(bottom: 18),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 20, 20, 16),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 26,
                    backgroundColor: K.button,
                    child: Text(
                      name.characters.first.toUpperCase(),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 22,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          name,
                          style: K.h3,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          app.together ? 'Couple mode' : 'Personal',
                          style: K.small,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            const SizedBox(height: 8),
            tab('Home', Icons.home_outlined, 0),
            row(
              'Accounts',
              Icons.account_balance_wallet_outlined,
              () => page(const AccountsScreen()),
            ),
            tab('Records', Icons.receipt_long_outlined, 1),
            row(
              'Investments',
              Icons.trending_up_rounded,
              () => page(const PlannerScreen(PlanType.investment)),
            ),
            row(
              'Statistics',
              Icons.bar_chart_rounded,
              () => page(const ReportsScreen()),
            ),
            row(
              'Planned payments',
              Icons.event_repeat_outlined,
              () => page(const PlannerScreen(PlanType.bill)),
            ),
            row(
              'Budgets',
              Icons.pie_chart_outline_rounded,
              () => page(const BudgetsScreen()),
            ),
            row(
              'Debts',
              Icons.handshake_outlined,
              () => page(const DebtsScreen()),
            ),
            tab('Goals', Icons.flag_outlined, 2),
            row(
              'Shopping lists',
              Icons.shopping_cart_outlined,
              () => page(const PlannerScreen(PlanType.shopping)),
            ),
            row(
              'Warranties',
              Icons.verified_user_outlined,
              () => page(const PlannerScreen(PlanType.warranty)),
            ),
            row(
              'Group sharing',
              Icons.group_outlined,
              () => page(const CoupleModeScreen()),
            ),
            tab('Others', Icons.more_horiz_rounded, 3),
            const SizedBox(height: 8),
            const Divider(height: 1),
            const SizedBox(height: 8),
            row(
              'SMS review',
              Icons.sms_outlined,
              () => page(const ReviewScreen()),
            ),
            row(
              'Import bank statement',
              Icons.upload_file_outlined,
              () => page(const StatementReviewScreen()),
            ),
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              secondary: Icon(
                Icons.visibility_off_outlined,
                color: _drawerIconColors['Hide Amounts'],
              ),
              title: const Text('Hide Amounts'),
              value: !app.showBalance,
              onChanged: (_) => app.toggleBalance(),
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 20),
              leading: Icon(
                Icons.contrast_rounded,
                color: _drawerIconColors['Appearance'],
              ),
              title: const Text('Appearance'),
              subtitle: Text(appearanceLabel(app.appearance), style: K.small),
              onTap: () => showAppearancePicker(context, app),
            ),
            const Divider(height: 1),
            const SizedBox(height: 8),
            row(
              'Settings',
              Icons.settings_outlined,
              () => page(const SettingsScreen()),
            ),
          ],
        ),
      ),
    );
  }
}
