import 'package:flutter/material.dart';

import '../../theme.dart';
import '../../common/control_animation.dart';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/book_scope.dart';
import '../../common/account_identity.dart';
import '../../common/notice.dart';
import '../../common/sub_page.dart';
import '../entry_form/entry_form_screen.dart';
import '../plan_editor/plan_editor.dart';
import '../trackers/tracker_form.dart';
import 'plan_presentation.dart';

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
    String amount(int p) => app.showBalance ? planAmount(p) : K.masked;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Notice(
          '$name is projected to be ${amount(warning.shortage)} short for ${item.title} on ${planDateLabel(warning.day)}. Projected balance before payment: ${amount(warning.before)}. Payment: ${amount(warning.item.amount)}.${warning.expectedIncome > 0 ? ' Expected income of ${amount(warning.expectedIncome)} is shown separately.' : ''}',
          leading: source == null ? null : AccountBadge(source, size: 24),
        ),
        Wrap(
          children: [
            TextButton(
              onPressed: () => Navigator.push(
                context,
                SnappyPageRoute<void>(
                  builder: (_) => item.isTracked
                      ? TrackerForm(existing: item)
                      : PlanEditor(item.type, existing: item),
                ),
              ),
              child: const Text('Review paying account'),
            ),
            TextButton(
              onPressed: () => openEntryForm(
                context,
                EntryKind.transfer,
                toAccountId: source?.id,
              ),
              child: const Text('Review transfer'),
            ),
          ],
        ),
      ],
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
        for (final w in warnings) PaymentShortfallCard(w),
      ],
    );
  }
}
