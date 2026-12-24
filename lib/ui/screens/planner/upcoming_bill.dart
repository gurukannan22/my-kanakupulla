import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/account_identity.dart';
import '../../common/book_scope.dart';
import '../../common/category_circle.dart';
import '../../common/money_label.dart';
import '../../common/press_scale.dart';
import '../../common/push_page.dart';
import '../../common/service_logo.dart';
import '../../theme.dart';
import '../trackers/tracker_detail_screen.dart';
import 'plan_presentation.dart';
import 'planner_screen.dart';

/// Planned payments and transfers still to come, soonest first.
List<PlannerItem> upcomingBills(AppController app) =>
    app.items
        .where(
          (i) =>
              i.type == PlanType.bill &&
              !i.done &&
              i.date != null &&
              !app.planPastMaturity(i),
        )
        .toList()
      ..sort((a, b) => a.date!.compareTo(b.date!));

/// One planned payment: what, from which account, how much and when.
class UpcomingBill extends ConsumerWidget {
  const UpcomingBill(this.b, {super.key});
  final PlannerItem b;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final today = DateUtils.dateOnly(DateTime.now());
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final stack = MediaQuery.sizeOf(context).width < 330 * textScale;
    final secondaryStyle = K.small.copyWith(color: K.muted);

    void open() {
      HapticFeedback.selectionClick();
      pushPage(
        context,
        b.isTracked
            ? TrackerDetailScreen(b.id)
            : const PlannerScreen(PlanType.bill),
      );
    }

    final due = DateUtils.dateOnly(b.date!);
    final isOverdue = due.isBefore(today);
    final isDueToday = due == today;
    final formattedDate = planDateLabel(due, now: today);
    final dueLabel = isOverdue
        ? 'Overdue · $formattedDate'
        : isDueToday
        ? 'Due today'
        : 'Due $formattedDate';

    final sourceAccount = b.account.isNotEmpty
        ? app.accounts.where((a) => a.id == b.account).firstOrNull
        : null;
    final destinationAccount = b.destinationAccount.isNotEmpty
        ? app.accounts.where((a) => a.id == b.destinationAccount).firstOrNull
        : null;

    final accountLine = b.isTransfer
        ? (sourceAccount != null && destinationAccount != null
              ? (destinationAccount.name == b.title
                    ? 'From ${sourceAccount.name}'
                    : '${sourceAccount.name} → ${destinationAccount.name}')
              : destinationAccount != null && destinationAccount.name != b.title
              ? 'To ${destinationAccount.name}'
              : sourceAccount != null && sourceAccount.name != b.title
              ? 'From ${sourceAccount.name}'
              : null)
        : (sourceAccount != null && sourceAccount.name != b.title
              ? sourceAccount.name
              : null);

    final cadence = cadenceLabel(b);

    final metaParts = [
      ?accountLine,
      ?cadence,
      if (!b.isTransfer && b.note.isNotEmpty) b.note,
    ];
    final subtitle = metaParts.isNotEmpty
        ? metaParts.join(' · ')
        : (b.isTransfer ? 'Scheduled transfer' : 'Scheduled bill');

    final amountText = !app.showBalance
        ? K.masked
        : b.payment.variableAmount
        ? (b.amount > 0 ? 'Est. ${planAmount(b.amount)}' : 'Amount to confirm')
        : planAmount(b.amount);

    final right = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: stack
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        MoneyLabel(
          amountText,
          style: K.bodyStrong.copyWith(
            fontSize: 16,
            color: !app.showBalance ? K.muted : K.text,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Text(
          dueLabel,
          textAlign: stack ? TextAlign.start : TextAlign.end,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: secondaryStyle.copyWith(
            color: isOverdue
                ? K.destructive
                : isDueToday
                ? K.badgeAmber.fg
                : K.muted,
            fontWeight: isOverdue || isDueToday
                ? FontWeight.w600
                : FontWeight.w400,
          ),
        ),
      ],
    );

    return RepaintBoundary(
      child: PressInk(
        onTap: open,
        child: Container(
          constraints: const BoxConstraints(minHeight: 66),
          padding: const EdgeInsets.symmetric(
            horizontal: K.rowPad,
            vertical: 11,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              PlanIcon(b),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      b.title,
                      style: K.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: secondaryStyle,
                      maxLines: stack ? 2 : 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (stack) ...[const SizedBox(height: 6), right],
                  ],
                ),
              ),
              if (!stack) ...[
                const SizedBox(width: 12),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 150),
                  child: right,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// A plan's picture: its brand, the account it fills or its category.
class PlanIcon extends ConsumerWidget {
  const PlanIcon(this.item, {super.key});
  final PlannerItem item;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (item.isTracked) return ServiceLogo.forPlan(item, size: 42);
    final id = item.repaymentCardId ?? item.destinationAccount;
    final to = id.isEmpty
        ? null
        : ref
              .watch(bookStateProvider)
              .controller
              .accounts
              .where((a) => a.id == id)
              .firstOrNull;
    if (to != null) {
      return AccountBadge(
        to,
        size: 42,
        radius: K.s3,
        preset: item.payment.preset,
      );
    }
    return switch (item.type) {
      PlanType.bill || PlanType.template || PlanType.rule =>
        item.isTransfer
            ? CircleAvatar(
                radius: 21,
                backgroundColor: K.blue.fg,
                child: Icon(Icons.swap_horiz_rounded, color: K.blue.bg),
              )
            : CategoryCircle(
                item.note,
                icon: item.note.isEmpty ? Icons.event_repeat_rounded : null,
              ),
      _ => CircleAvatar(
        radius: 21,
        backgroundColor: planColors[item.type],
        child: Icon(planIcons[item.type], color: Colors.white, size: 22),
      ),
    };
  }
}
