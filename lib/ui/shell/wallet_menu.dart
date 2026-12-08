part of 'shell.dart';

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

class _WalletMenu extends ConsumerWidget {
  const _WalletMenu({required this.selected, required this.onTab});

  final int selected;
  final ValueChanged<int> onTab;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final repository = ref.watch(togetherRepositoryProvider);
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
            if (repository != null)
              row(
                'Together',
                Icons.group_outlined,
                () => page(OnlineCoupleScreen(repository: repository)),
              )
            else if (!app.local)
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
