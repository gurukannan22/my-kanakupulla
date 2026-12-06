import 'package:flutter/material.dart';

import '../../common/app_scope.dart';
import '../../common/chip_row.dart';
import '../../common/empty_state.dart';
import '../../common/goal_card.dart';
import '../../theme.dart';

class GoalsScreen extends StatefulWidget {
  const GoalsScreen({super.key});
  @override
  State<GoalsScreen> createState() => _GoalsScreenState();
}

class _GoalsScreenState extends State<GoalsScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(length: 3, vsync: this)
    ..addListener(() {
      if (!_tabs.indexIsChanging && mounted) setState(() {});
    });
  String _workspace = 'All';

  @override
  void dispose() {
    _tabs.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final filter = _GoalStatus.values[_tabs.index];
    final workspace = app.linked ? _workspace : 'All';
    final shown = app.allGoals.where((goal) {
      if (workspace == 'Personal' && goal.workspaceId != 'me') return false;
      if (workspace == 'Shared' && goal.workspaceId != 'together') return false;
      return switch (filter) {
        _GoalStatus.active => goal.active,
        _GoalStatus.paused => goal.paused && !goal.completed,
        _GoalStatus.reached => goal.completed,
      };
    }).toList();
    return Column(
      children: [
        Material(
          color: K.appBar,
          child: TabBar(
            controller: _tabs,
            indicatorSize: TabBarIndicatorSize.label,
            indicator: UnderlineTabIndicator(
              borderSide: BorderSide(color: K.text, width: 3),
              borderRadius: BorderRadius.vertical(top: Radius.circular(3)),
            ),
            labelColor: K.text,
            unselectedLabelColor: K.text,
            labelStyle: const TextStyle(fontSize: 15),
            dividerColor: Colors.transparent,
            tabs: const [
              Tab(text: 'Active'),
              Tab(text: 'Paused'),
              Tab(text: 'Reached'),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.fromLTRB(9, 9, 9, 96),
            children: [
              if (app.linked) ...[
                ChipRow(
                  options: const ['All', 'Personal', 'Shared'],
                  selected: workspace,
                  onSelected: (value) => setState(() => _workspace = value),
                ),
                const SizedBox(height: 8),
              ],
              if (shown.isEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: 40),
                  child: EmptyState(
                    title: 'No ${filter.name} goals',
                    message: switch (filter) {
                      _GoalStatus.active => 'Tap + to set a target and start tracking your savings.',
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
                for (final (i, goal) in shown.indexed) ...[
                  GoalCard(goal, toneIndex: i),
                  const SizedBox(height: 9),
                ],
            ],
          ),
        ),
      ],
    );
  }
}

enum _GoalStatus { active, paused, reached }
