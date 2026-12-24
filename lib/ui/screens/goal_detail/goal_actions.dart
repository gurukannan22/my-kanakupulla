import 'package:flutter/material.dart';

import '../../../application/app_controller.dart';
import '../../../domain/ledger.dart';
import '../../common/confirm_removal.dart';
import '../../common/undo_snack.dart';

/// Asks, deletes the goal, closes its screen and offers to bring it back.
Future<void> deleteGoalFlow(
  BuildContext context,
  AppController app,
  Goal goal,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final confirmed = await confirmRemoval(
    context,
    title: 'Delete "${goal.title}"?',
    message: 'Your money does not move. Records, accounts and planned payments linked to this goal stay, without the goal.',
  );
  if (!confirmed || !context.mounted) return;
  final undo = app.deleteGoal(goal);
  Navigator.of(context).pop();
  if (undo != null) showUndo(messenger, 'Goal deleted.', undo);
}
