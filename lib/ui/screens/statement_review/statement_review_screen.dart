import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/adaptive_pair.dart';
import '../../common/book_scope.dart';
import '../../common/icon_square.dart';
import '../../common/k_badge.dart';
import '../../common/k_card.dart';
import '../../common/ledger_icons.dart';
import '../../common/money_label.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../import_review/import_review.dart';

/// Parsed bank statement lines shown before anything is imported.
class StatementReviewScreen extends ConsumerWidget {
  const StatementReviewScreen({super.key});

  static const _lines = [
    ('Online shopping', 'Shopping', 239900),
    ('Fuel', 'Transport', 310000),
    ('Food delivery', 'Dining out', 48600),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(bookStateProvider).controller.local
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
                KBadge('Preview only', tone: K.badgeAmber),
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
