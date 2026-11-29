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
  String _filter = 'All goals';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final all = app.allGoals;
    final options = [
      'All goals',
      'In progress',
      'Completed',
      if (app.linked) ...['Personal', 'Shared'],
    ];
    final filter = options.contains(_filter) ? _filter : 'All goals';
    final shown = all.where((g) {
      return switch (filter) {
        'In progress' => !g.completed,
        'Completed' => g.completed,
        'Personal' => g.workspaceId == 'me',
        'Shared' => g.workspaceId == 'together',
        _ => true,
      };
    }).toList();
    final allocated = all.fold<int>(0, (s, g) => s + g.savedPaise);
    final active = all.where((g) => !g.completed).length;
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 32),
      children: [
        const PageHeading(
          title: 'Big plans. Little steps.',
          subtitle: 'A place for the things that matter to you.',
        ),
        const SizedBox(height: 22),
        KCard(
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('Total allocated to goals', style: K.label),
                    const SizedBox(height: 6),
                    Text(
                      app.showBalance ? money(allocated) : '₹ ••••',
                      style: K.metric,
                    ),
                    const SizedBox(height: 4),
                    Text('Plans, not additional assets', style: K.small),
                  ],
                ),
              ),
              Container(width: 1, height: 56, color: K.border),
              const SizedBox(width: 16),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const IconSquare(Icons.eco_outlined, size: 30, radius: 8),
                  const SizedBox(height: 8),
                  Text('In progress', style: K.small),
                  Text(
                    '$active thoughtful plan${active == 1 ? '' : 's'}',
                    style: K.title,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        ChipRow(
          options: options,
          selected: filter,
          onSelected: (v) => setState(() => _filter = v),
        ),
        const SizedBox(height: 14),
        if (shown.isEmpty)
          EmptyState(
            title: filter == 'Completed'
                ? 'Good things take their own time.'
                : 'A fresh start for your plans',
            message: filter == 'Completed'
                ? 'Finished goals will rest here.'
                : 'No goals to show in this view.',
          )
        else
          for (final (i, g) in shown.indexed) ...[
            GoalCard(g, toneIndex: i),
            const SizedBox(height: 10),
          ],
        const SizedBox(height: 4),
        DottedNewGoal(onTap: () => openAddGoal(context)),
        const SizedBox(height: 28),
        const DemoFooter(),
      ],
    );
  }
}

class DottedNewGoal extends StatelessWidget {
  const DottedNewGoal({super.key, required this.onTap});
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => KCard(
    color: K.soft,
    borderColor: const Color(0xffd7dfd0),
    radius: 12,
    onTap: onTap,
    child: Row(
      children: [
        const IconSquare(Icons.add_rounded, size: 40, radius: 9),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text("What's your next little big thing?", style: K.title),
              const SizedBox(height: 2),
              Text('Create a goal, just for you or together.', style: K.small),
            ],
          ),
        ),
      ],
    ),
  );
}
