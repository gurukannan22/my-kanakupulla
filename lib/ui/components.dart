import 'package:flutter/material.dart' hide Split, Visibility;

import '../domain/ledger.dart';
import '../app_state.dart';
import 'screens/record_editor.dart';
import 'theme.dart';
import 'widgets.dart';

String recordTypeLabel(LedgerTransaction t) =>
    t.balanceAdjustmentPaise == null ? kindLabel(t.kind) : 'Adjustment';

String signedAmount(LedgerTransaction t) {
  final adjustment = t.balanceAdjustmentPaise;
  if (adjustment != null) {
    return money(adjustment, signed: true, showPaise: true);
  }
  if (t.refundOf != null) return money(t.amountPaise, signed: true);
  return switch (t.kind) {
    TransactionKind.income => money(t.amountPaise, signed: true),
    TransactionKind.expense => money(t.postings.isEmpty ? 0 : -t.amountPaise),
    TransactionKind.transfer => money(t.amountPaise),
  };
}

/// A ledger row: coloured icon, title, category · visibility, signed amount.
class TxRow extends StatelessWidget {
  const TxRow(this.t, {super.key, this.showDivider = true});
  final LedgerTransaction t;
  final bool showDivider;

  @override
  Widget build(BuildContext context) {
    final shared = t.visibility == Visibility.shared;
    final review = t.status == RecordStatus.needsReview;
    final refund = t.refundOf != null;
    final amount = AppScope.of(context).showBalance
        ? signedAmount(t)
        : '₹ ••••';
    return InkWell(
      onTap: () => showTransactionDetails(context, t),
      child: Container(
        padding: const EdgeInsets.fromLTRB(16, 14, 12, 14),
        decoration: BoxDecoration(
          border: showDivider
              ? const Border(bottom: BorderSide(color: K.divider))
              : null,
        ),
        child: Row(
          children: [
            IconSquare(
              categoryIcon(t.category),
              tone: categoryTone(t.category),
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: AdaptivePair(
                primary: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      t.title,
                      style: K.bodyStrong,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 6,
                      runSpacing: 3,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        if (t.category.isNotEmpty &&
                            t.category.trim().toLowerCase() !=
                                t.title.trim().toLowerCase())
                          Text(t.category, style: K.small),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              shared
                                  ? Icons.group_outlined
                                  : Icons.lock_outline,
                              size: 11,
                              color: K.muted,
                            ),
                            const SizedBox(width: 3),
                            Flexible(
                              child: Text(
                                shared ? 'Shared' : 'Only you',
                                style: K.small.copyWith(color: K.muted),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ],
                ),
                secondary: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    MoneyLabel(
                      amount,
                      style: K.amount.copyWith(
                        color: refund || t.kind == TransactionKind.income
                            ? K.positive
                            : K.text,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      review
                          ? 'Needs review'
                          : refund
                          ? 'Refund'
                          : recordTypeLabel(t),
                      style: review
                          ? K.small.copyWith(color: K.badgeAmber.fg)
                          : K.small,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(width: 4),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: Color(0xffc3cab9),
            ),
          ],
        ),
      ),
    );
  }
}

/// Bottom sheet with the full record.
Future<void> showTransactionDetails(BuildContext context, LedgerTransaction t) {
  final shared = t.visibility == Visibility.shared;
  final split = t.split;
  return showModalBottomSheet(
    context: context,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 22),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: IconSquare(
                categoryIcon(t.category),
                tone: categoryTone(t.category),
                size: 52,
                radius: 14,
              ),
            ),
            const SizedBox(height: 12),
            Text(t.title, style: K.h3, textAlign: TextAlign.center),
            const SizedBox(height: 6),
            Center(
              child: MoneyLabel(
                AppScope.of(context).showBalance ? signedAmount(t) : '₹ ••••',
                style: K.metric.copyWith(
                  fontSize: 30,
                  color: t.refundOf != null || t.kind == TransactionKind.income
                      ? K.positive
                      : K.text,
                ),
              ),
            ),
            const SizedBox(height: 10),
            Wrap(
              alignment: WrapAlignment.center,
              spacing: 6,
              runSpacing: 6,
              children: [
                switch (t.status) {
                  RecordStatus.verified => const KBadge('Verified'),
                  RecordStatus.needsReview => const KBadge(
                    'Needs review',
                    tone: K.badgeAmber,
                  ),
                  RecordStatus.provisional => const KBadge(
                    'Provisional',
                    tone: K.badgeAmber,
                  ),
                },
                if (t.balanceAdjustmentPaise != null)
                  const KBadge('Not income or spending', tone: K.blue)
                else if (t.kind == TransactionKind.transfer)
                  const KBadge('Transfer · not an expense', tone: K.blue),
              ],
            ),
            const SizedBox(height: 18),
            KCard(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 4),
              child: Column(
                children: [
                  if (t.foreignAmount case final amount?) ...[
                    DetailRow(
                      'Original amount',
                      AppScope.of(context).showBalance
                          ? amount.display
                          : '••••',
                    ),
                    const Divider(),
                  ],
                  DetailRow('Date', '${dayMonth(t.date)} ${t.date.year}'),
                  const Divider(),
                  DetailRow(
                    'Type',
                    t.refundOf == null ? recordTypeLabel(t) : 'Refund',
                  ),
                  if (t.labels.isNotEmpty) ...[
                    const Divider(),
                    DetailRow('Labels', t.labels.join(', ')),
                  ],
                  if (t.category.isNotEmpty) ...[
                    const Divider(),
                    DetailRow('Category', t.category),
                  ],
                  if (t.accountLabel.isNotEmpty) ...[
                    const Divider(),
                    DetailRow('Source', t.accountLabel),
                  ],
                  const Divider(),
                  DetailRow(
                    'Visibility',
                    shared ? 'You and partner · Shared' : 'Only you · Private',
                  ),
                  if (split != null) ...[
                    const Divider(),
                    DetailRow('Paid by', split.paidByMe ? 'You' : 'Partner'),
                    const Divider(),
                    DetailRow(
                      'Your share',
                      money(
                        (expenseShares(
                                  AppScope.of(context).repo
                                      .transactionsFor(t.workspaceId),
                                )[t] ??
                                t.spendingPaise)
                            .abs(),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if ((t.workspaceId == 'me' || AppScope.of(context).linked) &&
                t.kind == TransactionKind.expense &&
                t.refundOf == null &&
                AppScope.of(context).refundable(t) > 0)
              TextButton(
                onPressed: () async {
                  final app = AppScope.of(context);
                  final p = await amountDialog(
                    context,
                    'Refund received',
                    maximum: app.refundable(t),
                  );
                  if (p != null && context.mounted) {
                    app.refund(t, p);
                    Navigator.pop(context);
                  }
                },
                child: const Text('Record refund'),
              ),
            if (t.status == RecordStatus.needsReview) ...[
              const SizedBox(height: 14),
              const Notice(
                'Detected automatically. It counts as provisional until you '
                'confirm it.',
                tone: K.noticeWarn,
              ),
            ],
            const SizedBox(height: 18),
            if (t.status == RecordStatus.needsReview)
              FilledButton(
                onPressed: () {
                  AppScope.of(context)
                      .revise(t, t.revised(status: RecordStatus.verified));
                  Navigator.pop(context);
                },
                child: const Text('Confirm transaction'),
              ),
            TextButton(
              onPressed: () {
                final nav = Navigator.of(context);
                nav.pop();
                nav.push(MaterialPageRoute(builder: (_) => RecordEditor(t)));
              },
              child: const Text('Edit transaction'),
            ),
            if (canCloneRecord(t, AppScope.of(context)))
              TextButton.icon(
                onPressed: () {
                  final nav = Navigator.of(context);
                  nav.pop();
                  nav.push(
                    MaterialPageRoute<void>(
                      builder: (_) => RecordEditor(t, copy: true),
                    ),
                  );
                },
                icon: const Icon(Icons.copy_outlined, size: 18),
                label: const Text('Duplicate transaction'),
              ),
            OutlinedButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Close'),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Goal tile in the Figma style: tinted card, symbol, badge, progress.
class GoalCard extends StatelessWidget {
  const GoalCard(this.goal, {super.key, this.toneIndex = 0});
  final Goal goal;
  final int toneIndex;

  static const _themes = [
    (
      Color(0xfff1f5eb),
      Color(0xffe3e8dc),
      Tone(Color(0xffdfe9d2), Color(0xff6a8655)),
      Color(0xffe0e7d7),
      Color(0xff789662),
    ),
    (
      Color(0xfffaf0e8),
      Color(0xffede3d9),
      Tone(Color(0xfff3ddca), Color(0xffb28b63)),
      Color(0xffecdfcf),
      Color(0xffc3a27e),
    ),
    (
      Color(0xfff2eef7),
      Color(0xffe5dfeb),
      Tone(Color(0xffe6def1), Color(0xff9680ab)),
      Color(0xffe3daee),
      Color(0xffa18bb5),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final (bg, border, symbol, track, fill) = _themes[toneIndex % 3];
    final shared = goal.workspaceId == 'together';
    return KCard(
      onTap: goal.completed
          ? null
          : () async {
              final app = AppScope.of(context);
              final amount = await amountDialog(
                context,
                'Contribute to ${goal.title}',
                maximum: goal.remainingPaise,
              );
              if (amount != null && context.mounted) {
                app.contribute(goal, amount);
              }
            },
      color: bg,
      borderColor: border,
      radius: 12,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              IconSquare(
                goalIcon(goal.icon),
                tone: symbol,
                size: 40,
                radius: 9,
              ),
              const Spacer(),
              Flexible(
                child: KBadge(
                  shared ? 'Together' : 'Personal',
                  icon: shared ? Icons.group_outlined : Icons.lock_outline,
                  tone: Tone(K.surface.withValues(alpha: .7), symbol.fg),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            goal.title,
            style: K.h3.copyWith(fontWeight: const FontWeight(550)),
          ),
          const SizedBox(height: 4),
          if (goal.targetDate != null)
            Text(
              'Target ${dayMonth(goal.targetDate!)} ${goal.targetDate!.year}',
              style: K.small,
            ),
          Text.rich(
            TextSpan(
              children: [
                TextSpan(text: money(goal.savedPaise), style: K.bodyStrong),
                TextSpan(text: ' of ${money(goal.targetPaise)}'),
              ],
            ),
            style: K.label,
          ),
          const SizedBox(height: 14),
          KProgress(goal.progress, track: track, fill: fill),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: Text(
                  goal.completed
                      ? 'Target reached'
                      : '${(goal.progress * 100).floor()}% of the way there',
                  style: K.small.copyWith(color: symbol.fg),
                ),
              ),
              Flexible(
                child: Text(
                  goal.detail,
                  style: K.small,
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
