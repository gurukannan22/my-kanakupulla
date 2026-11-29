import 'package:flutter/material.dart';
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

class Shell extends StatefulWidget {
  const Shell({super.key});
  @override
  State<Shell> createState() => _ShellState();
}

class _ShellState extends State<Shell> {
  int _tab = 0;

  void _go(int i) => setState(() => _tab = i);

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
      child: Scaffold(
        drawer: _AppDrawer(onTab: _go),
        appBar: AppBar(
          backgroundColor: K.canvas,
          surfaceTintColor: Colors.transparent,
          titleSpacing: 12,
          title: const Brand(),
          actions: [
            IconButton(
              tooltip: app.showBalance ? 'Hide balances' : 'Show balances',
              onPressed: app.toggleBalance,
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
        body: SafeArea(
          top: false,
          child: IndexedStack(
            index: _tab,
            children: [
              HomeScreen(onTab: _go, onAdd: () => showAddSheet(context)),
              TransactionsScreen(onAdd: () => showAddSheet(context)),
              const GoalsScreen(),
              const MoreScreen(),
            ],
          ),
        ),
        bottomNavigationBar: _BottomNav(
          index: _tab,
          onTap: _go,
          onAdd: () => showAddSheet(context),
        ),
      ),
    );
  }
}

class _AppDrawer extends StatelessWidget {
  const _AppDrawer({required this.onTab});
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    void openScreen(Widget screen) {
      Navigator.pop(context);
      Navigator.push(context, MaterialPageRoute(builder: (_) => screen));
    }

    return Drawer(
      child: SafeArea(
        child: ListView(
          padding: const EdgeInsets.symmetric(vertical: 8),
          children: [
            ListTile(
              leading: CircleAvatar(
                backgroundColor: K.sage.bg,
                child: Text(
                  app.profileName.trim().isNotEmpty
                      ? app.profileName.trim()[0].toUpperCase()
                      : '?',
                  style: TextStyle(
                    color: K.sage.fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              title: Text(app.profileName, style: K.h3),
              subtitle: const Text('My Wallet · Self-secured'),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.home_outlined),
              title: const Text('Home'),
              onTap: () {
                Navigator.pop(context);
                onTab(0);
              },
            ),
            ListTile(
              leading: const Icon(Icons.account_balance_outlined),
              title: const Text('Accounts'),
              onTap: () => openScreen(const AccountsScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.receipt_long_outlined),
              title: const Text('Records'),
              onTap: () {
                Navigator.pop(context);
                onTab(1);
              },
            ),
            ListTile(
              leading: const Icon(Icons.event_repeat_outlined),
              title: const Text('Planned payments'),
              onTap: () => openScreen(const PlannerScreen(PlanType.bill)),
            ),
            ListTile(
              leading: const Icon(Icons.account_balance_wallet_outlined),
              title: const Text('Budgets'),
              onTap: () => openScreen(const BudgetsScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.handshake_outlined),
              title: const Text('Debts'),
              onTap: () => openScreen(const DebtsScreen()),
            ),
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: const Text('Goals'),
              onTap: () {
                Navigator.pop(context);
                onTab(2);
              },
            ),
            ListTile(
              leading: const Icon(Icons.insights_outlined),
              title: const Text('Reports'),
              onTap: () => openScreen(const ReportsScreen()),
            ),
            const Divider(),
            ListTile(
              leading: const Icon(Icons.shield_outlined),
              title: const Text('Data & Privacy'),
              onTap: () => openScreen(const DataControls()),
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

  Widget _item(int i) {
    final (icon, active, label) = _items[i];
    final selected = i == index;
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
                duration: const Duration(milliseconds: 180),
                curve: Curves.easeOut,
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
                child: Icon(
                  selected ? active : icon,
                  size: 22,
                  color: selected ? K.navActive : K.navInactive,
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
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: K.surface,
      border: Border(top: BorderSide(color: K.border)),
    ),
    child: SafeArea(
      top: false,
      child: SizedBox(
        height:
            66 + (MediaQuery.textScalerOf(context).scale(11) - 11).clamp(0, 22),
        child: Row(
          children: [
            _item(0),
            _item(1),
            Expanded(
              child: Center(
                child: Semantics(
                  button: true,
                  label: 'Add transaction',
                  onTap: onAdd,
                  excludeSemantics: true,
                  child: Material(
                    color: const Color(0xff2d6147),
                    elevation: 3,
                    shadowColor: const Color(0x552d6147),
                    borderRadius: BorderRadius.circular(14),
                    child: InkWell(
                      onTap: onAdd,
                      borderRadius: BorderRadius.circular(14),
                      child: const SizedBox(
                        width: 48,
                        height: 48,
                        child: Icon(Icons.add_rounded, color: Colors.white),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            _item(2),
            _item(3),
          ],
        ),
      ),
    ),
  );
}
