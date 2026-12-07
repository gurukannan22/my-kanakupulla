import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/k_card.dart';
import '../../common/sub_page.dart';
import '../../common/tx_row.dart';
import '../import_review/import_review.dart';

/// Records detected from SMS that the person has not confirmed yet.
class ReviewScreen extends ConsumerWidget {
  const ReviewScreen({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    if (app.local) return const ImportReview(sms: true);
    final items = app.needsReview;
    return SubPage(
      eyebrow: 'SMS review',
      title: 'A quick look, then done.',
      subtitle: 'Detected records stay provisional until you confirm them.',
      children: [
        FilledButton(
          onPressed: () => Navigator.push(
            context,
            MaterialPageRoute(builder: (_) => const ImportReview(sms: true)),
          ),
          child: const Text("Review bank messages"),
        ),
        if (items.isEmpty)
          const EmptyState(
            title: 'All caught up',
            message: 'Nothing is waiting for your review.',
          )
        else
          KCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, t) in items.indexed)
                  TxRow(t, showDivider: i < items.length - 1),
              ],
            ),
          ),
      ],
    );
  }
}
