import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/account_group.dart';
import '../../common/app_services.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../theme.dart';
import '../../shell/tab_page.dart';
import 'online_couple_screen.dart';
import '../../common/reveal.dart';

class TogetherTab extends ConsumerWidget {
  const TogetherTab({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final repo = ref.watch(togetherRepositoryProvider);
    if (repo != null) {
      return OnlineCoupleScreen(key: ObjectKey(repo), repository: repo);
    }
    final auth = ref.watch(authServiceProvider);
    return TabPage(
      title: 'Together',
      body: RevealGroup(
        child: ListView(
          padding: const EdgeInsets.only(bottom: K.s8),
          children: revealAll([
            TogetherHero(
              icon: auth == null
                  ? Icons.cloud_off_rounded
                  : Icons.person_rounded,
              second: auth == null ? null : Icons.person_add_alt_1_rounded,
              title: auth == null
                  ? 'Together is unavailable'
                  : 'Plan finances together',
              message: auth == null
                  ? 'Cloud sharing is not configured in this build. Your personal book works offline on this device.'
                  : 'Invite your partner, split shared expenses, share monthly totals and plan goals.',
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(K.pad, K.s5, K.pad, 0),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const AccountGroup(button: true),
                  MenuGroup(
                    title: 'How Together works',
                    children: [
                      MenuRow(
                        icon: Icons.lock_rounded,
                        title: 'Private by default',
                        subtitle: 'Your personal accounts and records stay on your book.',
                      ),
                      MenuRow(
                        icon: Icons.share_rounded,
                        title: 'Explicit sharing',
                        subtitle: 'Only expenses, budgets, goals, and totals you share appear here.',
                      ),
                      MenuRow(
                        icon: Icons.exit_to_app_rounded,
                        title: 'Leave any time',
                        subtitle: 'Either partner can close the shared space whenever they want.',
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ]),
        ),
      ),
    );
  }
}
