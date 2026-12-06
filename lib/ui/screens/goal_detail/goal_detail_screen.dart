import 'package:flutter/material.dart';

import '../../common/amount_dialog.dart';
import '../../common/app_scope.dart';
import '../../common/detail_row.dart';
import '../../common/k_card.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';

class GoalDetailScreen extends StatelessWidget {
  const GoalDetailScreen({
    super.key,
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
