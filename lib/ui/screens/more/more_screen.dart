import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/account_group.dart';
import '../../common/app_services.dart';
import '../../common/app_update_state.dart';
import '../../common/app_version.dart';
import '../../common/backup_row.dart';
import '../../common/book_scope.dart';
import '../../common/brand.dart';
import '../../common/demo_footer.dart';
import '../../common/menu_row.dart';
import '../../theme.dart';
import '../../common/header_block.dart';
import '../../shell/tab_page.dart';
import '../devices/devices_screen.dart';
import '../../common/reveal.dart';
import '../explore/app_features.dart';
import '../explore/feature_tile.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final auth = ref.watch(authServiceProvider);
    ref.watch(authChangesProvider);
    return TabPage(
      title: 'More',
      body: RevealGroup(
        child: ListView(
          padding: const EdgeInsets.only(bottom: K.s8),
          children: revealAll([
            HeaderBlock(
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 25,
                    backgroundColor: K.onTintFill,
                    child: Text(
                      (app.ownName ?? 'You')[0].toUpperCase(),
                      style: K.h2.copyWith(color: K.onTint),
                    ),
                  ),
                  const SizedBox(width: K.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          app.ownName ?? 'You',
                          style: K.h3.copyWith(color: K.onTint),
                        ),
                        Text(
                          auth?.signedIn == true
                              ? (auth!.email ?? 'Google account')
                              : 'On this device',
                          style: K.headerNote,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(K.pad, K.s3, K.pad, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const UpdateRow(),
                  if (auth?.signedIn == true &&
                      ref.watch(cloudBackupProvider) != null) ...const [
                    BackupRow(),
                    DevicesRow(),
                    SizedBox(height: K.s4),
                  ],
                  const AccountGroup(),
                  FeatureGrid([
                    for (final f in AppFeature.values)
                      if (f.group == FeatureGroup.money ||
                          f.group == FeatureGroup.capture)
                        f,
                  ]),
                  const SizedBox(height: K.s5),
                  FeatureRows(
                    title: FeatureGroup.settings.label,
                    features: [
                      for (final f in AppFeature.values)
                        if (f.group == FeatureGroup.settings) f,
                    ],
                  ),
                  MenuRow(
                    icon: Icons.visibility_off_outlined,
                    color: const Color(0xff8c6d53),
                    title: 'Hide balances',
                    subtitle: 'Mask amounts on Home',
                    trailing: Switch(
                      value: !app.showBalance,
                      onChanged: (_) {
                        HapticFeedback.selectionClick();
                        app.toggleBalance();
                      },
                    ),
                  ),
                  const SignOutGroup(),
                  const SizedBox(height: 24),
                  const DemoFooter(),
                  const SizedBox(height: 16),
                  const Center(child: Brand(iconSize: 24, centered: true)),
                  const SizedBox(height: 6),
                  const Center(child: AppVersionLabel()),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
