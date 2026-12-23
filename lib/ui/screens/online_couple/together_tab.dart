import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/account_group.dart';
import '../../common/app_services.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../theme.dart';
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
    return RevealGroup(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 92),
        children: revealAll([
          KCard(
            borderColor: K.border,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                IconSquare(
                  auth == null
                      ? Icons.cloud_off_rounded
                      : Icons.people_outline_rounded,
                  size: 46,
                  radius: 12,
                  tone: auth == null ? K.sand : K.blue,
                ),
                const SizedBox(height: 16),
                Text(
                  auth == null
                      ? 'Together is unavailable'
                      : 'Plan finances together',
                  style: K.h2,
                ),
                const SizedBox(height: 8),
                Text(
                  auth == null
                      ? 'Cloud sharing is not configured in this build. Your personal book works offline on this device.'
                      : 'Sign in with Google to invite your partner, split shared expenses, share monthly totals, and plan joint budgets and goals.',
                  style: K.body,
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          const AccountGroup(),
          MenuGroup(
            title: 'How Together works',
            borderColor: K.border,
            children: [
              MenuRow(
                icon: Icons.lock_outline_rounded,
                tone: K.sage,
                title: 'Private by default',
                subtitle:
                    'Your personal accounts and records stay on your book.',
              ),
              MenuRow(
                icon: Icons.compare_arrows_rounded,
                tone: K.blue,
                title: 'Explicit sharing',
                subtitle: 'Only expenses, budgets, goals, and totals you share appear here.',
              ),
              MenuRow(
                icon: Icons.exit_to_app_rounded,
                tone: K.peach,
                title: 'Leave any time',
                subtitle: 'Either partner can close the shared space whenever they want.',
              ),
            ],
          ),
        ]),
      ),
    );
  }
}
