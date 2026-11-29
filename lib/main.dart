import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'app_state.dart';
import 'auth/auth_service.dart';
import 'supabase_config.dart';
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
  await Supabase.initialize(
    url: supabaseUrl,
    publishableKey: supabasePublishableKey,
  );
  runApp(FinanceApp(auth: SupabaseAuthService()));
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
  late final AppController _controller = widget.controller ?? AppController();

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
    return Scaffold(
      appBar: AppBar(
        backgroundColor: K.canvas,
        surfaceTintColor: Colors.transparent,
        titleSpacing: 20,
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
                child: CircleAvatar(
                  radius: 16,
                  backgroundColor: K.sage.bg,
                  child: Text(
                    app.profileName[0],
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
        ],
      ),
      body: SafeArea(
        top: false,
        child: IndexedStack(
          index: _tab,
          children: [
            HomeScreen(onTab: _go, onAdd: () => showAddSheet(context)),
            const TransactionsScreen(),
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
                  horizontal: 14,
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
              Text(
                label,
                style: TextStyle(
                  fontSize: 11,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                  color: selected ? K.navActive : K.navInactive,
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
        height: 66,
        child: Row(
          children: [
            _item(0),
            _item(1),
            Expanded(
              child: Center(
                child: Semantics(
                  button: true,
                  label: 'Add transaction',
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
                        width: 47,
                        height: 47,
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
