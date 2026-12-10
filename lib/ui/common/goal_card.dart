import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../domain/gold_weight.dart';
import '../../domain/ledger.dart';
import '../screens/goal_detail/goal_detail_screen.dart';
import '../theme.dart';
import 'adaptive_pair.dart';
import 'book_scope.dart';
import 'control_animation.dart';
import 'glass_press.dart';
import 'ledger_icons.dart';
import 'push_page.dart';

/// Goal tile in the Figma style: tinted card, symbol, badge, progress.
/// Bright circle colours for goal icons, as in the reference goal list.
const goalCircleColors = [
  Color(0xff6fd14a),
  Color(0xff6ab4a8),
  Color(0xfff2b33d),
  Color(0xff5b8fe0),
  Color(0xffd0609a),
];

class GoalCard extends ConsumerWidget {
  const GoalCard(this.goal, {super.key, this.toneIndex = 0});
  final Goal goal;
  final int toneIndex;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final showBalance = ref.watch(
      bookStateProvider.select((book) => book.controller.showBalance),
    );
    final reduced = MediaQuery.disableAnimationsOf(context);
    final tone = [K.sage, K.blue, K.lilac][toneIndex % 3];
    final circle = goalCircleColors[toneIndex % goalCircleColors.length];
    final date = goal.completed ? goal.reachedDate : goal.targetDate;
    String short(DateTime d) =>
        '${d.day.toString().padLeft(2, '0')}/'
        '${d.month.toString().padLeft(2, '0')}/'
        '${(d.year % 100).toString().padLeft(2, '0')}';
    final green = K.pick(const Color(0xff5cc98a), const Color(0xff1e8a47));
    return GlassPress(
      haptic: true,
      onTap: () => pushPage(
        context,
        GoalDetailScreen(
          id: goal.id,
          workspace: goal.workspaceId,
          tone: tone,
        ),
      ),
      child: Material(
        color: K.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(10),
          side: BorderSide(color: K.border),
        ),
        clipBehavior: Clip.antiAlias,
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
              if (showBalance) ...[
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
                    child: AnimatedFractionallySizedBox(
                      duration: reduced ? Duration.zero : kMeterDuration,
                      curve: kSnapCurve,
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
                  showBalance
                      ? 'Saved: ${goal.isGold ? goldWeight(goal.savedGoldMg) : money(goal.savedPaise, showPaise: true)}'
                      : 'Amounts hidden',
                  style: TextStyle(color: green, fontSize: 15),
                ),
                secondary: showBalance
                    ? Text(
                        'Goal: ${goal.isGold ? goldWeight(goal.targetGoldMg!) : money(goal.targetPaise, showPaise: true)}',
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
