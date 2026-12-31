import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/book_scope.dart';
import '../../common/account_identity.dart';
import '../../common/k_card.dart';
import '../../common/k_progress.dart';
import '../../common/menu_row.dart';
import '../../common/push_page.dart';
import '../../common/row_actions.dart';
import '../../common/sub_page.dart';
import '../entry_form/entry_form_screen.dart';
import '../plan_editor/plan_editor.dart';
import '../trackers/tracker_form.dart';
import 'plan_presentation.dart';

/// The first of [warnings] in full, with a way to the rest.
class ShortfallSummary extends StatelessWidget {
  const ShortfallSummary(this.warnings, {super.key});
  final List<PaymentShortfall> warnings;

  @override
  Widget build(BuildContext context) {
    if (warnings.isEmpty) return const SizedBox.shrink();
    final more = warnings.length - 1;
    return Padding(
      padding: const EdgeInsets.only(bottom: K.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          PaymentShortfallCard(warnings.first),
          if (more > 0)
            MenuRow(
              icon: Icons.warning_amber_rounded,
              title: more == 1
                  ? '1 more payment is short'
                  : '$more more payments are short',
              subtitle: 'In the next 30 days',
              onTap: () => pushPage(context, const ShortfallsScreen()),
            ),
        ],
      ),
    );
  }
}

/// One payment its account cannot cover: how much is missing, what the account
/// will have by then, and the two ways to fix it.
class PaymentShortfallCard extends ConsumerWidget {
  const PaymentShortfallCard(this.warning, {super.key});
  final PaymentShortfall warning;
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final item = app.items.where((i) => i.id == warning.item.id).firstOrNull;
    if (item == null) return const SizedBox.shrink();
    final source = app.accounts.where((a) => a.id == item.account).firstOrNull;
    final name = source?.name ?? 'Paying account';
    final shown = app.showBalance;
    String amount(int p) => shown ? planAmount(p) : K.masked;
    final tone = K.noticeWarn;
    final note = K.small.copyWith(color: tone.fg);
    final figure = note.copyWith(fontWeight: FontWeight.w600);
    final needed = warning.item.amount;
    return KCard(
      color: tone.bg,
      radius: K.rMd,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (source == null)
                Icon(Icons.warning_amber_rounded, size: 40, color: tone.fg)
              else
                AccountBadge(source, size: 40, radius: K.s3),
              const SizedBox(width: K.s4),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '$name is ${amount(warning.shortage)} short',
                      style: K.title.copyWith(color: tone.fg),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'For ${item.title}, due ${planDateLabel(warning.day)}',
                      style: note,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: K.s3),
          if (shown) ...[
            ExcludeSemantics(
              child: KProgress(
                needed <= 0 ? 0 : warning.before / needed,
                fill: tone.fg,
                track: tone.fg.withValues(alpha: .18),
              ),
            ),
            const SizedBox(height: K.s2),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: K.s4,
              children: [
                Text('Will have ${amount(warning.before)}', style: figure),
                Text('Needs ${amount(needed)}', style: figure),
              ],
            ),
          ],
          if (warning.expectedIncome > 0) ...[
            const SizedBox(height: K.s1),
            Text(
              'Not counting ${amount(warning.expectedIncome)} of expected income',
              style: note,
            ),
          ],
          const SizedBox(height: K.s3),
          RowActions(
            strong: true,
            children: [
              if (!app.together)
                TextButton(
                  onPressed: () => openEntryForm(
                    context,
                    EntryKind.transfer,
                    toAccountId: source?.id,
                    // Hidden amounts are typed by the owner.
                    amountPaise: shown ? warning.shortage : null,
                  ),
                  child: const Text('Move money in'),
                ),
              TextButton(
                onPressed: () => Navigator.push(
                  context,
                  SnappyPageRoute<void>(
                    builder: (_) => item.isTracked
                        ? TrackerForm(existing: item)
                        : PlanEditor(item.type, existing: item),
                  ),
                ),
                child: const Text('Edit payment'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class ShortfallsScreen extends ConsumerWidget {
  const ShortfallsScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final warnings = ref
        .watch(bookStateProvider)
        .controller
        .paymentShortfalls();
    return SubPage(
      title: 'Upcoming shortfalls',
      subtitle: 'Overdue payments and the next 30 days',
      children: [
        if (warnings.isEmpty) const Text('Upcoming payments are covered.'),
        for (final w in warnings)
          Padding(
            padding: const EdgeInsets.only(bottom: K.s3),
            child: PaymentShortfallCard(w),
          ),
      ],
    );
  }
}
