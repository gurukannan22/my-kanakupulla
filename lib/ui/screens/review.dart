import 'package:flutter/material.dart';

import '../../app_state.dart';
import '../components.dart';
import '../theme.dart';
import 'import_review.dart';
import '../widgets.dart';

/// Records detected from SMS that the person has not confirmed yet.
class ReviewScreen extends StatelessWidget {
  const ReviewScreen({super.key});
  @override
  Widget build(BuildContext context) {
    if (AppScope.of(context).local) return const ImportReview(sms: true);
    final items = AppScope.of(context).needsReview;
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
          child: const Text("Review messages on device"),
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
        const SizedBox(height: 14),
        const Notice(
          'Messages are read on this device only. Nothing is uploaded.',
          icon: Icons.lock_outline,
        ),
      ],
    );
  }
}

/// Parsed bank statement lines shown before anything is imported.
class StatementReviewScreen extends StatelessWidget {
  const StatementReviewScreen({super.key});

  static const _lines = [
    ('Online shopping', 'Shopping', 239900),
    ('Fuel', 'Transport', 310000),
    ('Food delivery', 'Dining out', 48600),
  ];

  @override
  Widget build(BuildContext context) => AppScope.of(context).local
      ? const ImportReview()
      : SubPage(
          eyebrow: 'Statement review',
          title: 'Check before it counts.',
          subtitle: 'Lines found in your statement. Nothing has been imported.',
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 14,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const KBadge('Preview only', tone: K.badgeAmber),
                Text('${_lines.length} lines found', style: K.small),
              ],
            ),
            const SizedBox(height: 12),
            KCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (i, (title, category, paise))
                      in _lines.indexed) ...[
                    if (i > 0) const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        children: [
                          IconSquare(
                            categoryIcon(category),
                            tone: categoryTone(category),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: AdaptivePair(
                              primary: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(title, style: K.bodyStrong),
                                  Text(category, style: K.small),
                                ],
                              ),
                              secondary: MoneyLabel(money(paise)),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 14),
            OutlinedButton(
              onPressed: () => Navigator.push(
                context,
                MaterialPageRoute(builder: (_) => const ImportReview()),
              ),
              child: const Text('Choose your own statement'),
            ),
          ],
        );
}
