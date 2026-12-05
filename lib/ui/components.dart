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

/// The record's effect in paise: positive for money in, negative for out.
int recordSignedPaise(LedgerTransaction t) {
  final adjustment = t.balanceAdjustmentPaise;
  if (adjustment != null) return adjustment;
  if (t.refundOf != null) return t.amountPaise;
  return switch (t.kind) {
    TransactionKind.income => t.amountPaise,
    TransactionKind.expense => t.postings.isEmpty ? 0 : -t.amountPaise,
    TransactionKind.transfer => 0,
  };
}

/// Bright, readable label chip colours, picked by the label's text.
const recordLabelColors = [
  Color(0xffe88fae),
  Color(0xfff2c16b),
  Color(0xff9db8ee),
  Color(0xff8fd1a8),
  Color(0xffc39be6),
  Color(0xfff0a07a),
];

Color recordLabelColor(String label) {
  var hash = 0;
  for (final unit in label.toLowerCase().codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return recordLabelColors[hash % recordLabelColors.length];
}

/// The record's heading: its category, or what kind of record it is.
String recordHeading(LedgerTransaction t) {
  if (t.balanceAdjustmentPaise != null) return 'Balance adjustment';
  if (t.refundOf != null) return 'Refund';
  if (t.kind == TransactionKind.transfer) return 'Transfer';
  return t.category.trim().isEmpty ? kindLabel(t.kind) : t.category;
}

/// Which account the record touched; "From → To" for transfers.
String recordRoute(LedgerTransaction t, Map<String, String> names) {
  String? name(Posting p) => names[p.accountId];
  if (t.kind == TransactionKind.transfer && t.balanceAdjustmentPaise == null) {
    final from = t.postings.where((p) => p.amountPaise < 0).map(name).nonNulls;
    final to = t.postings.where((p) => p.amountPaise > 0).map(name).nonNulls;
    if (from.isNotEmpty && to.isNotEmpty) return '${from.first} → ${to.first}';
  }
  final own = t.postings.map(name).nonNulls;
  if (own.isNotEmpty) return own.first;
  return t.accountLabel;
}

/// Green with "+" for money in; everything else stays in ink, because the
/// sign already says which way the money went.
Color recordAmountColor(LedgerTransaction t) =>
    recordSignedPaise(t) > 0 ? K.positive : K.text;

/// Running total of every account after each record, newest first.
Map<String, int> balancesAfter(
  Iterable<LedgerAccount> accounts,
  Iterable<LedgerTransaction> transactions,
) {
  final ids = {
    for (final a in accounts)
      if (a.isFinancialAccount) a.id,
  };
  final ordered = transactions.toList()
    ..sort((a, b) => b.date.compareTo(a.date));
  var running = netWorth(accounts, transactions);
  final result = <String, int>{};
  for (final t in ordered) {
    result[t.id] = running;
    for (final p in t.postings) {
      if (ids.contains(p.accountId)) running -= p.amountPaise;
    }
  }
  return result;
}

/// A record row: category circle, heading, account and date, note and
/// labels on the left; the signed amount and the balance after it on the
/// right, sharing one right edge.
class TxRow extends StatelessWidget {
  const TxRow(this.t, {super.key, this.showDivider = true, this.balanceAfter});
  final LedgerTransaction t;
  final bool showDivider;

  /// Total of all accounts after this record, when the list knows it.
  final int? balanceAfter;

  static const _figures = [FontFeature.tabularFigures()];

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final shared = t.visibility == Visibility.shared;
    final review = t.status == RecordStatus.needsReview;
    final transfer =
        t.kind == TransactionKind.transfer && t.balanceAdjustmentPaise == null;
    final heading = recordHeading(t);
    final names = {
      for (final a in app.repo.accountsFor(t.workspaceId)) a.id: a.name,
    };
    final route = recordRoute(t, names);
    final date = dayMonth(t.date.toLocal());
    final note = t.title.trim();
    final repeats = {
      heading.trim().toLowerCase(),
      kindLabel(t.kind).toLowerCase(),
      t.category.trim().toLowerCase(),
    };
    final showNote = note.isNotEmpty && !repeats.contains(note.toLowerCase());
    final tone = transfer ? K.blue : categoryTone(t.category);
    final icon = transfer ? Icons.swap_horiz_rounded : categoryIcon(t.category);
    final textScale = MediaQuery.textScalerOf(context).scale(16) / 16;
    final stack = MediaQuery.sizeOf(context).width < 330 * textScale;
    final secondary = K.small.copyWith(color: K.muted);

    final after = balanceAfter;
    final right = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: stack
          ? CrossAxisAlignment.start
          : CrossAxisAlignment.end,
      children: [
        MoneyLabel(
          app.showBalance ? signedAmount(t) : '₹ ••••',
          style: K.bodyStrong.copyWith(
            fontSize: 16,
            color: recordAmountColor(t),
            fontFeatures: _figures,
          ),
        ),
        if (after != null && app.showBalance) ...[
          const SizedBox(height: 2),
          Text(
            money(after, showPaise: true),
            style: secondary.copyWith(fontFeatures: _figures),
          ),
        ],
      ],
    );

    return InkWell(
      onTap: () => showTransactionDetails(context, t),
      child: Container(
        constraints: const BoxConstraints(minHeight: 72),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        decoration: BoxDecoration(
          border: showDivider
              ? Border(bottom: BorderSide(color: K.divider))
              : null,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 40,
              height: 40,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: tone.bg,
                    child: Icon(icon, color: tone.fg, size: 20),
                  ),
                  if (t.status == RecordStatus.verified || review)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Tooltip(
                        message: review ? 'Needs review' : 'Confirmed',
                        child: Container(
                          decoration: BoxDecoration(
                            color: review ? K.badgeAmber.fg : K.positive,
                            shape: BoxShape.circle,
                            border: Border.all(color: K.surface, width: 2),
                          ),
                          padding: const EdgeInsets.all(1),
                          child: Icon(
                            review ? Icons.priority_high_rounded : Icons.check,
                            size: 10,
                            color: K.surface,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    heading,
                    style: K.title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    route.isEmpty ? date : '$route · $date',
                    style: secondary,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (showNote) ...[
                    const SizedBox(height: 2),
                    Text(
                      '"$note"',
                      style: secondary.copyWith(fontStyle: FontStyle.italic),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  if (shared || t.labels.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        if (shared) const RecordLabelChip('Shared'),
                        for (final label in t.labels) RecordLabelChip(label),
                      ],
                    ),
                  ],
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
    );
  }
}

/// A filled, rounded label chip; [onDeleted] adds a remove button.
class RecordLabelChip extends StatelessWidget {
  const RecordLabelChip(this.label, {super.key, this.onDeleted});
  final String label;
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final color = recordLabelColor(label);
    return Container(
      constraints: const BoxConstraints(minHeight: 24),
      padding: EdgeInsets.fromLTRB(10, 3, onDeleted == null ? 10 : 4, 3),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(
              label,
              style: K.small.copyWith(
                color: const Color(0xff2b2b2b),
                fontWeight: FontWeight.w600,
              ),
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
            ),
          ),
          if (onDeleted != null)
            IconButton(
              tooltip: 'Remove label $label',
              visualDensity: VisualDensity.compact,
              iconSize: 18,
              onPressed: onDeleted,
              icon: const Icon(Icons.cancel, color: Colors.white),
            ),
        ],
      ),
    );
  }
}

/// Opens the full Record detail screen.
Future<void> showTransactionDetails(
  BuildContext context,
  LedgerTransaction t,
) =>
    Navigator.of(context)
        .push<void>(MaterialPageRoute(builder: (_) => RecordEditor(t)));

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
    final green = K.pick(const Color(0xff5cc98a), const Color(0xff1e8a47));
    return Material(
      color: K.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: K.border),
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
                          style: TextStyle(color: K.text, fontSize: 17),
                        ),
                        if (date != null)
                          Text(
                            '${goal.completed ? 'Reached on' : 'Target date'} '
                            '${short(date)}',
                            style: TextStyle(color: K.muted, fontSize: 13),
                          )
                        else if (goal.completed)
                          Text(
                            'Target reached',
                            style: TextStyle(color: K.muted, fontSize: 13),
                          ),
                        if (goal.workspaceId == 'together')
                          Text(
                            'Together',
                            style: TextStyle(color: K.muted, fontSize: 13),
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
                      color: K.track,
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
                  style: TextStyle(color: green, fontSize: 15),
                ),
                secondary: app.showBalance
                    ? Text(
                        'Goal: ${money(goal.targetPaise, showPaise: true)}',
                        style: TextStyle(color: K.muted, fontSize: 15),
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

/// One row of 32px pill choices inside 44px touch targets; scrolls sideways.
class PillChoices extends StatelessWidget {
  const PillChoices({
    super.key,
    required this.options,
    required this.selected,
    required this.onSelected,
  });
  final List<String> options;
  final String selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) => SingleChildScrollView(
    scrollDirection: Axis.horizontal,
    child: Row(
      children: [
        for (final o in options)
          Semantics(
            button: true,
            selected: o == selected,
            child: InkWell(
              borderRadius: BorderRadius.circular(99),
              onTap: () => onSelected(o),
              child: SizedBox(
                height: 44,
                child: Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Center(
                    child: Container(
                      height: 32,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: o == selected ? K.text : Colors.transparent,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(
                          color: o == selected ? K.text : K.border,
                        ),
                      ),
                      child: Text(
                        o,
                        style: K.small.copyWith(
                          fontWeight: FontWeight.w600,
                          color: o == selected ? K.surface : K.muted,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}
