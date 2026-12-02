import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_state.dart';
import 'data/device_session.dart';
import 'auth/auth_service.dart';
import 'supabase_config.dart';
import 'domain/planner.dart';
import 'ui/screens/budgets.dart';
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

  Widget _quickAction(String label, IconData icon, VoidCallback open) =>
      Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: FilledButton.tonalIcon(
          icon: Icon(icon, size: 20),
          label: Text(label),
          onPressed: () {
            setState(() => _quickAddOpen = false);
            open();
          },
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
          title: Text(const ['Home', 'Transactions', 'Goals', 'More'][_tab]),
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
              ),
            ),
            IconButton(
              tooltip: 'Settings and privacy',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const SettingsScreen()),
              ),
              icon: const Icon(Icons.settings_outlined),
            ),
            const SizedBox(width: 8),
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
                color: Colors.black26,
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
              _quickAction('Templates', Icons.copy_outlined, () async {
                final template = await chooseTransactionTemplate(context);
                if (context.mounted && template != null) {
                  await openTransactionComposer(context, template: template);
                }
              }),
              if (!app.together)
                _quickAction(
                  'Transfer',
                  Icons.swap_horiz_rounded,
                  () => openTransactionComposer(context, transfer: true),
                ),
              _quickAction(
                'New record',
                Icons.edit_outlined,
                () => openTransactionComposer(context),
              ),
              _quickAction(
                'More add options',
                Icons.more_horiz,
                () => showAddSheet(context),
              ),
            ],
            FloatingActionButton(
              tooltip: _quickAddOpen
                  ? 'Close quick actions'
                  : 'Add transaction',
              backgroundColor: K.button,
              foregroundColor: Colors.white,
              onPressed: () => setState(() => _quickAddOpen = !_quickAddOpen),
              child: Icon(
                _quickAddOpen ? Icons.close_rounded : Icons.add_rounded,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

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
      return ListTile(
        leading: Icon(icon, size: 21),
        title: Text(title),
        selected: active,
        selectedTileColor: K.sage.bg,
        selectedColor: K.green,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
        onTap: onTap,
      );
    }

    Widget tab(String title, IconData icon, int index) => row(title, icon, () {
      nav.pop();
      onTab(index);
    }, tab: index);

    return Drawer(
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      semanticLabel: 'Navigation menu',
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 18),
          children: [
            ListTile(
              leading: const IconSquare(Icons.account_balance_wallet_outlined),
              title: Text(app.profileName, style: K.h3),
              subtitle: const Text('Kanakupulla'),
            ),
            const Divider(height: 20),
            tab('Home', Icons.home_outlined, 0),
            row(
              'Accounts',
              Icons.account_balance_outlined,
              () => page(const AccountsScreen()),
            ),
            tab('Activity', Icons.receipt_long_outlined, 1),
            tab('Goals', Icons.flag_outlined, 2),
            tab('More', Icons.grid_view_outlined, 3),
            row(
              'Investments',
              Icons.trending_up,
              () => page(const PlannerScreen(PlanType.investment)),
            ),
            row(
              'Reports',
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
              Icons.pie_chart_outline,
              () => page(const BudgetsScreen()),
            ),
            row(
              'Debts',
              Icons.handshake_outlined,
              () => page(const DebtsScreen()),
            ),
            const Divider(height: 20),
            row(
              'Shopping list',
              Icons.shopping_bag_outlined,
              () => page(const PlannerScreen(PlanType.shopping)),
            ),
            row(
              'Warranties',
              Icons.verified_user_outlined,
              () => page(const PlannerScreen(PlanType.warranty)),
            ),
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
            const Divider(height: 20),
            SwitchListTile(
              title: const Text('Hide amounts'),
              value: !app.showBalance,
              onChanged: (_) => app.toggleBalance(),
            ),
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
