import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../components.dart';
import '../theme.dart';
import '../widgets.dart';
import 'create_forms.dart';

class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});
  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen> {
  _GoalStatus _filter = _GoalStatus.active;
  String _workspace = 'All';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final workspace = app.linked ? _workspace : 'All';
    final shown = app.allGoals.where((goal) {
      if (workspace == 'Personal' && goal.workspaceId != 'me') return false;
      if (workspace == 'Shared' && goal.workspaceId != 'together') return false;
      return switch (_filter) {
        _GoalStatus.active => goal.active,
        _GoalStatus.paused => goal.paused && !goal.completed,
        _GoalStatus.reached => goal.completed,
      };
    }).toList();
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 92),
      children: [
        Text('Savings goals', style: K.h1),
        const SizedBox(height: 12),
        FilledButton.icon(
          onPressed: () => openAddGoal(context),
          icon: const Icon(Icons.add_rounded),
          label: const Text('Add goal'),
        ),
        const SizedBox(height: 18),
        Segmented<_GoalStatus>(
          options: const {
            _GoalStatus.active: 'Active',
            _GoalStatus.paused: 'Paused',
            _GoalStatus.reached: 'Reached',
          },
          value: _filter,
          onChanged: (value) => setState(() => _filter = value),
        ),
        if (app.linked) ...[
          const SizedBox(height: 8),
          ChipRow(
            options: const ['All', 'Personal', 'Shared'],
            selected: workspace,
            onSelected: (value) => setState(() => _workspace = value),
          ),
        ],
        const SizedBox(height: 14),
        if (shown.isEmpty)
          EmptyState(
            title: 'No ${_filter.name} goals',
            message: switch (_filter) {
              _GoalStatus.active =>
                'Set a target to start tracking your savings.',
              _GoalStatus.paused => 'Goals you pause will appear here.',
              _GoalStatus.reached =>
                'Goals appear here when you save the full amount.',
            },
            icon: switch (_filter) {
              _GoalStatus.active => Icons.flag_outlined,
              _GoalStatus.paused => Icons.pause_circle_outline,
              _GoalStatus.reached => Icons.check_circle_outline,
            },
          )
        else
          for (final (i, goal) in shown.indexed) ...[
            GoalCard(goal, toneIndex: i),
            const SizedBox(height: 10),
          ],
      ],
    );
  }
}

enum _GoalStatus { active, paused, reached }
