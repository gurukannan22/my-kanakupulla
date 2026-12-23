import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../common/book_scope.dart';
import '../../common/detail_row.dart';
import '../../theme.dart';
import '../record_editor/transaction_details.dart';
import '../../common/full_date.dart';
import '../../common/control_animation.dart';

class GoalPurchases extends ConsumerWidget {
  const GoalPurchases({super.key, required this.goal});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final purchases = app.goalPurchases(goal);
    final available = app.availableGoalPurchases(goal);
    if (purchases.isEmpty && available.isEmpty) return const SizedBox.shrink();
    final spent = app.goalPurchasedPaise(goal);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: 16),
        Text('Goal purchases', style: K.bodyStrong),
        if (purchases.isNotEmpty && app.showBalance) ...[
          DetailRow('Spent', money(spent, showPaise: true)),
          DetailRow(
            'Left from savings',
            money(
              (goal.savedPaise - spent).clamp(0, goal.savedPaise),
              showPaise: true,
            ),
          ),
        ],
        for (final purchase in purchases)
          ListTile(
            contentPadding: EdgeInsets.zero,
            title: Text(purchase.title),
            subtitle: Text(fullDate(purchase.date)),
            onTap: () => showTransactionDetails(context, purchase),
            trailing: IconButton(
              tooltip: 'Unlink purchase',
              icon: const Icon(Icons.link_off),
              onPressed: () => app.unlinkGoalPurchase(goal, purchase),
            ),
          ),
        if (available.isNotEmpty)
          OutlinedButton(
            onPressed: () async {
              final purchase = await showSnappyDialog<LedgerTransaction>(
                context: context,
                builder: (dialog) => SimpleDialog(
                  title: const Text('Link a purchase from Activity'),
                  children: [
                    for (final record in available)
                      SimpleDialogOption(
                        onPressed: () => Navigator.pop(dialog, record),
                        child: Text(
                          [
                            record.title,
                            fullDate(record.date),
                            if (app.showBalance)
                              money(record.amountPaise, showPaise: true),
                          ].join(' · '),
                        ),
                      ),
                  ],
                ),
              );
              if (purchase != null && context.mounted) {
                app.linkGoalPurchase(goal, purchase);
              }
            },
            child: const Text('Link purchase'),
          ),
      ],
    );
  }
}
