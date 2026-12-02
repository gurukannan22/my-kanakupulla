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
                        if (shared) Text('Shared', style: K.small),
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
                  if (shared) ...[
                    const Divider(),
                    const DetailRow('Workspace', 'Together'),
                  ],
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
/// Bright circle colours for goal icons, as in the reference goal list.
const goalCircleColors = [
  Color(0xff6fd14a),
  Color(0xff6ab4a8),
  Color(0xfff2b33d),
  Color(0xff5b8fe0),
  Color(0xffd0609a),
];

class GoalCard extends StatelessWidget {
  const GoalCard(this.goal, {super.key, this.toneIndex = 0});
  final Goal goal;
  final int toneIndex;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final tone = [K.sage, K.blue, K.lilac][toneIndex % 3];
    final circle = goalCircleColors[toneIndex % goalCircleColors.length];
    final date = goal.completed ? goal.reachedDate : goal.targetDate;
    String short(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/'
        '${(d.year % 100).toString().padLeft(2, '0')}';
    const green = Color(0xff5cc98a);
    return Material(
      color: const Color(0xff222222),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: const BorderSide(color: Color(0xff2e2e2e)),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => _GoalDetail(
              id: goal.id,
              workspace: goal.workspaceId,
              tone: tone,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 16,
                    backgroundColor: circle,
                    child: Icon(
                      goalIcon(goal.icon),
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          goal.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: K.text, fontSize: 17),
                        ),
                        if (date != null)
                          Text(
                            '${goal.completed ? 'Reached on' : 'Target date'} '
                            '${short(date)}',
                            style: const TextStyle(
                              color: Color(0xff9a9a9a),
                              fontSize: 13,
                            ),
                          )
                        else if (goal.completed)
                          const Text(
                            'Target reached',
                            style: TextStyle(
                              color: Color(0xff9a9a9a),
                              fontSize: 13,
                            ),
                          ),
                        if (goal.workspaceId == 'together')
                          const Text(
                            'Together',
                            style: TextStyle(
                              color: Color(0xff9a9a9a),
                              fontSize: 13,
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (app.showBalance) ...[
                Semantics(
                  label: 'Goal progress',
                  value: '${(goal.progress * 100).round()}%',
                  child: Container(
                    height: 16,
                    decoration: BoxDecoration(
                      color: const Color(0xff3a3d42),
                      borderRadius: BorderRadius.circular(4),
                    ),
                    alignment: Alignment.centerLeft,
                    child: FractionallySizedBox(
                      widthFactor: goal.progress.clamp(0.0, 1.0),
                      heightFactor: 1,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: green,
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(height: 10),
              ],
              AdaptivePair(
                primary: Text(
                  app.showBalance
                      ? 'Saved: ${money(goal.savedPaise, showPaise: true)}'
                      : 'Amounts hidden',
                  style: const TextStyle(color: green, fontSize: 15),
                ),
                secondary: app.showBalance
                    ? Text(
                        'Goal: ${money(goal.targetPaise, showPaise: true)}',
                        style: const TextStyle(
                          color: Color(0xffb0b0b0),
                          fontSize: 15,
                        ),
                      )
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _GoalDetail extends StatelessWidget {
  const _GoalDetail({
    required this.id,
    required this.workspace,
    required this.tone,
  });

  final String id, workspace;
  final Tone tone;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final goal = app.allGoals
        .where((goal) => goal.id == id && goal.workspaceId == workspace)
        .firstOrNull;
    if (goal == null) {
      return const SubPage(
        title: 'Goal',
        children: [Text('This goal is unavailable.')],
      );
    }
    final weekly = goal.weeklyTargetPaise(DateTime.now());
    final dates = MaterialLocalizations.of(context);
    final percent = '${(goal.progress * 100).floor()}%';
    return SubPage(
      title: goal.title,
      eyebrow: goal.completed
          ? 'Reached'
          : goal.paused
          ? 'Paused'
          : 'Active',
      children: [
        KCard(
          child: Column(
            children: [
              if (app.showBalance)
                SizedBox.square(
                  dimension: 150,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      TweenAnimationBuilder<double>(
                        tween: Tween(begin: 0, end: goal.progress),
                        duration: MediaQuery.disableAnimationsOf(context)
                            ? Duration.zero
                            : const Duration(milliseconds: 320),
                        curve: Curves.easeOutCubic,
                        builder: (context, value, _) =>
                            CircularProgressIndicator(
                              value: value,
                              strokeWidth: 9,
                              strokeCap: StrokeCap.round,
                              color: tone.fg,
                              backgroundColor: K.hover,
                              semanticsLabel: 'Goal progress',
                              semanticsValue: percent,
                            ),
                      ),
                      Center(child: Text(percent, style: K.h1)),
                    ],
                  ),
                )
              else
                const Text('Amounts hidden'),
              const SizedBox(height: 16),
              if (app.showBalance) ...[
                DetailRow('Saved', money(goal.savedPaise, showPaise: true)),
                DetailRow('Target', money(goal.targetPaise, showPaise: true)),
                if (!goal.completed)
                  DetailRow(
                    'Remaining',
                    money(goal.remainingPaise, showPaise: true),
                  ),
                if (weekly != null)
                  DetailRow(
                    'Weekly savings target',
                    money(weekly, showPaise: true),
                  ),
              ],
              if (goal.targetDate case final date?)
                DetailRow('Target date', dates.formatMediumDate(date)),
              if (goal.reachedDate case final date?)
                DetailRow('Reached on', dates.formatMediumDate(date)),
              if (goal.detail.isNotEmpty) DetailRow('Notes', goal.detail),
            ],
          ),
        ),
        if (!goal.completed) ...[
          const SizedBox(height: 16),
          if (goal.active)
            FilledButton.icon(
              icon: const Icon(Icons.add_rounded),
              label: const Text('Add savings'),
              onPressed: () async {
                final amount = await amountDialog(
                  context,
                  'Add savings',
                  maximum: goal.remainingPaise,
                );
                if (amount != null && context.mounted) {
                  app.contribute(goal, amount);
                }
              },
            ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            onPressed: () => app.setGoalPaused(goal, !goal.paused),
            icon: Icon(
              goal.paused ? Icons.play_arrow_rounded : Icons.pause_rounded,
            ),
            label: Text(goal.paused ? 'Resume goal' : 'Pause goal'),
          ),
          TextButton.icon(
            onPressed: () async {
              final accepted = await showDialog<bool>(
                context: context,
                builder: (dialogContext) => AlertDialog(
                  title: const Text('Mark goal as reached?'),
                  content: const Text(
                    'The goal will move to Reached and keep its current saved amount.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(dialogContext),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(dialogContext, true),
                      child: const Text('Mark reached'),
                    ),
                  ],
                ),
              );
              if (context.mounted && accepted == true) {
                app.markGoalReached(goal);
              }
            },
            icon: const Icon(Icons.check_circle_outline),
            label: const Text('Mark as reached'),
          ),
        ],
      ],
    );
  }
}
