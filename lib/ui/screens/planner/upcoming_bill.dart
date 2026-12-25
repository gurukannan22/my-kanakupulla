import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../application/dues.dart';
import '../../../domain/dues.dart';
import '../../../domain/ledger.dart';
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
import '../dues/dues_screen.dart';
import '../explore/app_features.dart';
import '../gold_loans/gold_loans_screen.dart';
import '../trackers/tracker_detail_screen.dart';
import 'plan_presentation.dart';

/// The next payments of any kind, soonest first, each plan once.
List<Due> comingDues(AppController app, {int limit = 4}) =>
    app.duesWithin(366, repeats: false).take(limit).toList();

/// One thing to pay: what, from which account, how much and when.
class DueRow extends ConsumerWidget {
  const DueRow(this.due, {super.key});
  final Due due;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final today = DateUtils.dateOnly(DateTime.now());
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final stack = MediaQuery.sizeOf(context).width < 330 * textScale;
    final secondaryStyle = K.small.copyWith(color: K.muted);
    final card = due.card, pledge = due.pledge, plan = due.plan;

    void open() {
      HapticFeedback.selectionClick();
      if (card != null) {
        repayCard(context, app, card, amountPaise: due.amount);
        return;
      }
      pushPage<void>(
        context,
        pledge != null
            ? GoldPledgeScreen(pledge.id)
            : plan!.isTracked
            ? TrackerDetailScreen(plan.id)
            : DuePaymentScreen(plan.id),
      );
    }

    final on = DateUtils.dateOnly(due.date);
    final isOverdue = on.isBefore(today);
    final isDueToday = on == today;
    final near = on.difference(today).inDays <= 14;
    final dueLabel = isOverdue || near
        ? dueInWords(on, today)
        : 'Due ${planDateLabel(on, now: today)}';

    final estimated = due.estimated;
    final amountText = switch (due.amount) {
      null => 'Interest',
      _ when !app.showBalance => K.masked,
      0 => 'Amount to confirm',
      final paise => '${estimated ? 'Est. ' : ''}${planAmount(paise)}',
    };
    final title = card?.name ?? pledge?.title ?? plan!.title;
    final subtitle = card != null
        ? due.billed
              ? 'Card bill'
              : 'Card, bill not made yet'
        : pledge != null
        ? 'Gold loan renewal'
        : _planLine(app, plan!);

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
              if (card != null)
                AccountBadge(card, size: 42, radius: K.s3)
              else if (pledge != null)
                CircleAvatar(
                  radius: 21,
                  backgroundColor: AppFeature.goldLoans.color,
                  child: Icon(
                    AppFeature.goldLoans.icon,
                    color: K.onTint,
                    size: 22,
                  ),
                )
              else
                PlanIcon(plan!),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: K.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitle,
                      style: secondaryStyle,
                      maxLines: 2,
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

/// The accounts, how often it repeats and its category.
String _planLine(AppController app, PlannerItem b) {
  LedgerAccount? account(String id) =>
      id.isEmpty ? null : app.accounts.where((a) => a.id == id).firstOrNull;
  if (b.type == PlanType.card) return 'Card statement';
  final source = account(b.account),
      destination = account(b.destinationAccount);
  final accountLine = b.isTransfer
      ? (source != null && destination != null
            ? (destination.name == b.title
                  ? 'From ${source.name}'
                  : '${source.name} → ${destination.name}')
            : destination != null && destination.name != b.title
            ? 'To ${destination.name}'
            : source != null && source.name != b.title
            ? 'From ${source.name}'
            : null)
      : (source != null && source.name != b.title ? source.name : null);
  final parts = [
    ?accountLine,
    ?cadenceLabel(b),
    if (!b.isTransfer && b.note.isNotEmpty) b.note,
  ];
  return parts.isNotEmpty
      ? parts.join(' · ')
      : (b.isTransfer ? 'Scheduled transfer' : 'Scheduled bill');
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
