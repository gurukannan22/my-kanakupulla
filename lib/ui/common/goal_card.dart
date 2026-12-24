import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/gold_weight.dart';
import '../../domain/ledger.dart';
import '../screens/goal_detail/goal_detail_screen.dart';
import '../theme.dart';
import 'adaptive_pair.dart';
import 'book_scope.dart';
import 'glass_press.dart';
import 'header_block.dart';
import 'ledger_icons.dart';
import 'push_page.dart';
import 'full_date.dart';

/// Deep enough for small white text; goals take them in order.
const _goalColors = [
  Color(0xff206a8a),
  Color(0xff276a4a),
  Color(0xff7d5a12),
  Color(0xff6a4fa8),
  Color(0xff9a3f2e),
];

/// The colour of [goal]'s tile and page.
Color goalColor(List<Goal> goals, Goal goal) {
  final at = goals.indexWhere(
    (g) => g.id == goal.id && g.workspaceId == goal.workspaceId,
  );
  return _goalColors[(at < 0 ? 0 : at) % _goalColors.length];
}

/// A goal on its own colour: icon, date, how far along it is and a bar.
class GoalCard extends ConsumerWidget {
  const GoalCard(this.goal, {super.key});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final visible = ref.watch(
      bookStateProvider.select((book) => book.controller.showBalance),
    );
    final color = goalColor(ref.watch(bookGoalsProvider), goal);
    final date = goal.completed ? goal.reachedDate : goal.targetDate;
    final caption = [
      if (date != null)
        '${goal.completed ? 'Reached on' : 'By'} ${fullDate(date)}'
      else if (goal.completed)
        'Target reached',
      if (goal.paused && !goal.completed) 'Paused',
      if (goal.workspaceId == 'together') 'Together',
    ].join(' · ');
    String quantity(int units) => goal.isGold
        ? goldWeight(units)
        : money(units, showPaise: units % 100 != 0);
    final percent = '${(goal.progress * 100).floor()}%';
    return GlassPress(
      haptic: true,
      onTap: () => pushPage(
        context,
        GoalDetailScreen(id: goal.id, workspace: goal.workspaceId),
      ),
      child: Material(
        color: color,
        borderRadius: BorderRadius.circular(K.rMd),
        clipBehavior: Clip.antiAlias,
        child: Padding(
          padding: const EdgeInsets.all(K.s4),
          child: OnHeader(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(goalIcon(goal.icon), size: 26),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            goal.title,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: K.title.copyWith(color: K.onTint),
                          ),
                          if (caption.isNotEmpty)
                            Text(
                              caption,
                              style: K.small.copyWith(color: K.onTintMuted),
                            ),
                        ],
                      ),
                    ),
                    if (visible) ...[
                      const SizedBox(width: K.s2),
                      ExcludeSemantics(
                        child: Text(
                          percent,
                          style: K.h3.copyWith(color: K.onTint),
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: K.s3),
                if (visible) ...[
                  Semantics(
                    label: 'Goal progress',
                    value: percent,
                    excludeSemantics: true,
                    child: HeaderBar(goal.progress),
                  ),
                  const SizedBox(height: K.s2 + 2),
                ],
                AdaptivePair(
                  primary: Text(
                    visible
                        ? '${quantity(goal.isGold ? goal.savedGoldMg : goal.savedPaise)} saved'
                        : 'Amounts hidden',
                    style: K.small.copyWith(
                      color: K.onTint,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  secondary: visible
                      ? Text(
                          'Goal: ${quantity(goal.isGold ? goal.targetGoldMg! : goal.targetPaise)}',
                          style: K.small.copyWith(color: K.onTintMuted),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
