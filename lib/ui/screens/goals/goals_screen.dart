import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../explore/app_features.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/goal_card.dart';
import '../../theme.dart';
import '../../common/add_action.dart';
import '../../common/pill_choices.dart';
import '../../common/segmented.dart';
import '../../common/sub_page.dart';
import '../add_goal/add_goal_screen.dart';
import '../../common/page_tint.dart';

class GoalsScreen extends ConsumerStatefulWidget implements TintedPage {
  const GoalsScreen({super.key});
  @override
  Color pageTint(BuildContext context) => AppFeature.goals.color;

  @override
  ConsumerState<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends ConsumerState<GoalsScreen> {
  _GoalStatus _status = _GoalStatus.active;
  String _workspace = 'All';

  @override
  Widget build(BuildContext context) {
    final linked = ref.watch(
      bookStateProvider.select((book) => book.controller.linked),
    );
    final filter = _status;
    final workspace = linked ? _workspace : 'All';
    final shown = ref.watch(bookGoalsProvider).where((goal) {
      if (workspace == 'Personal' && goal.workspaceId != 'me') return false;
      if (workspace == 'Shared' && goal.workspaceId != 'together') return false;
      return switch (filter) {
        _GoalStatus.active => goal.active,
        _GoalStatus.paused => goal.paused && !goal.completed,
        _GoalStatus.reached => goal.completed,
      };
    }).toList();
    return SubPage(
      title: 'Goals',
      hero: linked
          ? Segmented<String>(
              options: const {
                'All': 'All',
                'Personal': 'Personal',
                'Shared': 'Shared',
              },
              value: workspace,
              onChanged: (value) => setState(() => _workspace = value),
            )
          : null,
      add: AddAction(label: 'Goal', onPressed: () => openAddGoal(context)),
      children: [
        PillChoices(
          options: [for (final s in _GoalStatus.values) s.label],
          selected: filter.label,
          onSelected: (label) => setState(
            () => _status = _GoalStatus.values.firstWhere(
              (s) => s.label == label,
            ),
          ),
        ),
        const SizedBox(height: K.s2),
        if (shown.isEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 40),
            child: EmptyState(
              title: 'No ${filter.name} goals',
              message: switch (filter) {
                _GoalStatus.active => 'Tap Goal below to set a target and start tracking your savings.',
                _GoalStatus.paused => 'Goals you pause will appear here.',
                _GoalStatus.reached =>
                  'Goals appear here when you save the full amount.',
              },
              icon: switch (filter) {
                _GoalStatus.active => Icons.flag_outlined,
                _GoalStatus.paused => Icons.pause_circle_outline,
                _GoalStatus.reached => Icons.check_circle_outline,
              },
            ),
          )
        else
          for (final goal in shown)
            Padding(
              padding: const EdgeInsets.only(bottom: K.s2),
              child: GoalCard(goal),
            ),
      ],
    );
  }
}

enum _GoalStatus {
  active('Active'),
  paused('Paused'),
  reached('Reached');

  const _GoalStatus(this.label);
  final String label;
}
