import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/planner.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/glass_press.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../common/push_page.dart';
import '../../theme.dart';
import '../add_account/add_account_screen.dart';
import '../add_goal/add_goal_screen.dart';
import '../entry_form/entry_form_screen.dart';
import '../planner/planner_screen.dart';

/// "Make a little update": choose what to record, then fill in a short form.
Future<void> showAddSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  showDragHandle: true,
  sheetAnimationStyle: sheetStyleOf(context),
  builder: (_) => const _AddSheet(),
);

class _AddSheet extends ConsumerWidget {
  const _AddSheet();

  void _then(BuildContext context, Future<void> Function(BuildContext) open) {
    HapticFeedback.selectionClick();
    final nav = Navigator.of(context);
    nav.pop();
    open(nav.context);
  }

  void _open(BuildContext context, EntryKind entry) {
    HapticFeedback.selectionClick();
    final nav = Navigator.of(context);
    nav.pop();
    openEntryForm(nav.context, entry);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final template = app.items
        .where((item) => item.type == PlanType.template && item.amount > 0)
        .firstOrNull;
    final tiles = [
      (EntryKind.expense, Icons.north_east_rounded, 'Expense', K.peach),
      (EntryKind.income, Icons.south_west_rounded, 'Income', K.sage),
      if (!app.together)
        (EntryKind.transfer, Icons.swap_horiz_rounded, 'Transfer', K.blue),
      if (!app.together)
        (
          EntryKind.repayment,
          Icons.call_received_rounded,
          'Repayment',
          K.sage,
        ),
      if (app.linked)
        (EntryKind.shared, Icons.handshake_outlined, 'Shared expense', K.lilac),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add transaction', style: K.h2),
            if (app.together) ...[
              const SizedBox(height: 4),
              Text('Together', style: K.label),
            ],
            const SizedBox(height: 16),
            KCard(
              padding: EdgeInsets.zero,
              borderColor: K.border,
              child: Column(
                children: [
                  for (final (i, (entry, icon, label, tone))
                      in tiles.indexed) ...[
                    if (i > 0) const Divider(),
                    GlassPress(
                      haptic: true,
                      onTap: () => _open(context, entry),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 14,
                        ),
                        child: Row(
                          children: [
                            IconSquare(icon, tone: tone, size: 36),
                            const SizedBox(width: 14),
                            Expanded(child: Text(label, style: K.bodyStrong)),
                            Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: K.faint,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                if (template != null)
                  TextButton.icon(
                    icon: const Icon(Icons.bookmark_outline),
                    label: Text('Template: ${template.title}'),
                    onPressed: () => _then(
                      context,
                      (context) =>
                          openTransactionComposer(context, template: template),
                    ),
                  ),
                TextButton.icon(
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  label: const Text('Templates'),
                  onPressed: () => _then(
                    context,
                    (context) => pushPage(
                      context,
                      const PlannerScreen(PlanType.template),
                    ),
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.account_balance_outlined, size: 18),
                  label: const Text('Add account'),
                  onPressed: () => _then(context, openAddAccount),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: const Text('Create goal'),
                  onPressed: () => _then(context, openAddGoal),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
