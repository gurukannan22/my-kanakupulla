import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/planner.dart';
import '../../common/account_group.dart';
import '../../common/app_services.dart';
import '../../common/appearance_picker.dart';
import '../../common/app_version.dart';
import '../../common/backup_row.dart';
import '../../common/book_scope.dart';
import '../../common/brand.dart';
import '../../common/demo_footer.dart';
import '../../common/k_card.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/push_page.dart';
import '../../theme.dart';
import '../accounts/accounts_screen.dart';
import '../capture_inbox/capture_inbox_screen.dart';
import '../devices/devices_screen.dart';
import '../earlier_copies/earlier_copies_screen.dart';
import '../data_controls/data_controls.dart';
import '../debts/debts_screen.dart';
import '../import_review/import_review.dart';
import '../payment_popup/payment_popup_screen.dart';
import '../planner/plan_presentation.dart';
import '../planner/planner_screen.dart';
import '../reports/reports_screen.dart';
import '../../common/reveal.dart';

class MoreScreen extends ConsumerWidget {
  const MoreScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final auth = ref.watch(authServiceProvider);
    ref.watch(authChangesProvider);
    return RevealGroup(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 92),
        children: revealAll([
          KCard(
            borderColor: K.border,
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.all(K.pad),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 22,
                        backgroundColor: K.sage.bg,
                        child: Text(
                          (app.ownName ?? 'You')[0].toUpperCase(),
                          style: TextStyle(
                            color: K.sage.fg,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 13),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(app.ownName ?? 'You', style: K.h3),
                            Text(
                              auth?.signedIn == true
                                  ? (auth!.email ?? 'Google account')
                                  : 'On this device',
                              style: K.small,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                if (auth?.signedIn == true &&
                    ref.watch(cloudBackupProvider) != null) ...[
                  const Divider(height: 1, indent: 63),
                  const BackupRow(),
                  const Divider(height: 1, indent: 63),
                  const DevicesRow(),
                ],
              ],
            ),
          ),
          const SizedBox(height: 22),
          const AccountGroup(),
          MenuGroup(
            title: 'Your money',
            children: [
              MenuRow(
                icon: Icons.account_balance_outlined,
                color: const Color(0xff4a7fd4),
                title: 'Accounts',
                onTap: () => pushPage(context, const AccountsScreen()),
              ),
            ],
          ),
          const SizedBox(height: 22),
          MenuGroup(
            title: 'Review',
            children: [
              MenuRow(
                icon: Icons.mark_email_unread_outlined,
                tone: K.sand,
                color: const Color(0xffd4a23a),
                title: 'SMS review',
                subtitle: app.pendingReviewCount == 0
                    ? 'All caught up'
                    : '${app.pendingReviewCount} waiting for you',
                onTap: () => pushPage(context, const ImportReview(sms: true)),
              ),
              MenuRow(
                icon: Icons.description_outlined,
                tone: K.peach,
                color: const Color(0xff2f9e9a),
                title: 'Import bank statement',
                subtitle: 'Review transactions before adding them',
                onTap: () => pushPage(context, const ImportReview()),
              ),
              if (ref.watch(deviceServicesProvider) != null ||
                  app.capturesToReview.isNotEmpty)
                MenuRow(
                  icon: Icons.bolt_rounded,
                  tone: K.sage,
                  color: const Color(0xff3fa66a),
                  title: 'Payments to save',
                  subtitle: app.capturesToReview.isEmpty
                      ? 'All caught up'
                      : '${app.capturesToReview.length} waiting for you',
                  onTap: () => pushPage(context, const CaptureInboxScreen()),
                ),
              if (ref.watch(deviceServicesProvider) != null)
                MenuRow(
                  icon: Icons.notifications_active_outlined,
                  tone: K.lilac,
                  color: const Color(0xff5c6bc0),
                  title: 'Payment pop-up',
                  subtitle: 'Log UPI payments as they happen',
                  onTap: () => pushPage(context, const PaymentPopupScreen()),
                ),
            ],
          ),
          const SizedBox(height: 22),
          MenuGroup(
            title: 'Debts and reports',
            children: [
              MenuRow(
                icon: Icons.handshake_outlined,
                color: const Color(0xff3fa66a),
                title: 'Debts',
                subtitle: 'Track what you lent and borrowed',
                onTap: () => pushPage(context, const DebtsScreen()),
              ),
              MenuRow(
                icon: Icons.bar_chart,
                color: const Color(0xff4a7fd4),
                title: 'Statistics',
                subtitle: 'Spending, assets and what you owe',
                onTap: () => pushPage(context, const ReportsScreen()),
              ),
            ],
          ),
          const SizedBox(height: 22),
          MenuGroup(
            title: 'Record settings',
            children: [
              for (final type in [PlanType.rule, PlanType.template])
                MenuRow(
                  icon: planIcons[type]!,
                  color: planColors[type],
                  title: planLabels[type]!,
                  onTap: () => pushPage(context, PlannerScreen(type)),
                ),
            ],
          ),
          const SizedBox(height: 22),
          MenuGroup(
            title: 'Display and data',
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
                color: const Color(0xff8c6d53),
                title: 'Hide balances',
                subtitle: 'Mask amounts on the dashboard',
                trailing: Switch(
                  value: !app.showBalance,
                  onChanged: (_) {
                    HapticFeedback.selectionClick();
                    app.toggleBalance();
                  },
                ),
              ),
              MenuRow(
                icon: Icons.tune_rounded,
                tone: K.blue,
                title: 'Data and display',
                subtitle: 'Dashboard, app lock and CSV export',
                onTap: () => pushPage(context, const DataControls()),
              ),
              if (app.earlierCopies != null)
                MenuRow(
                  icon: Icons.history_rounded,
                  color: const Color(0xff2f9e9a),
                  title: 'Earlier copies',
                  subtitle: 'Go back to how your records were',
                  onTap: () => pushPage(context, const EarlierCopiesScreen()),
                ),
            ],
          ),
          const SignOutGroup(),
          const SizedBox(height: 24),
          const DemoFooter(),
          const SizedBox(height: 16),
          const Center(child: Brand(iconSize: 24, centered: true)),
          const SizedBox(height: 6),
          const Center(child: AppVersionLabel()),
        ]),
      ),
    );
  }
}
