import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/account_group.dart';
import '../../common/book_scope.dart';
import '../../common/appearance_picker.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/push_page.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../couple/couple_mode_screen.dart';
import '../data_controls/data_controls.dart';

class SettingsScreen extends ConsumerWidget {
  const SettingsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    return SubPage(
      title: 'Settings',
      children: [
        const AccountGroup(),
        ListTile(
          title: const Text('Data and display'),
          subtitle: const Text('Dashboard, app lock and CSV export'),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => pushPage(context, const DataControls()),
        ),
        MenuGroup(
          title: 'Display',
          children: [
            MenuRow(
              icon: Icons.contrast_rounded,
              title: 'Appearance',
              subtitle: appearanceLabel(app.appearance),
              color: const Color(0xff7e57c2),
              onTap: () => showAppearancePicker(context, app),
            ),
            MenuRow(
              icon: Icons.visibility_off_outlined,
              title: 'Hide balances',
              subtitle: 'Mask amounts on the dashboard',
              trailing: Switch(
                value: !app.showBalance,
                onChanged: (_) => app.toggleBalance(),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        if (!app.local)
          MenuGroup(
            title: 'Sharing',
            children: [
              MenuRow(
                icon: Icons.favorite_border_rounded,
                tone: K.lilac,
                color: const Color(0xffd9577f),
                title: 'Couple mode',
                subtitle: app.linked
                    ? 'Linked with ${app.link.partnerName}'
                    : 'Off',
                onTap: () => pushPage(context, const CoupleModeScreen()),
              ),
            ],
          ),
      ],
    );
  }
}
