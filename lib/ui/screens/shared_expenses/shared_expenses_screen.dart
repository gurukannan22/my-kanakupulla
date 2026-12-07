import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../common/amount_dialog.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/k_card.dart';
import '../../common/notice.dart';
import '../../common/section_title.dart';
import '../../common/sub_page.dart';
import '../../common/tx_row.dart';
import '../../theme.dart';

class SharedExpensesScreen extends ConsumerWidget {
  const SharedExpensesScreen({super.key});

  Future<void> _settle(
    BuildContext context,
    WidgetRef ref,
    int net,
    String partner,
  ) async {
    final app = ref.read(bookControllerProvider);
    final amount = await amountDialog(
      context,
      net > 0 ? 'Payment from $partner' : 'Payment to $partner',
      maximum: net.abs(),
    );
    if (amount != null && context.mounted) app.settleUp(amount);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    if (!app.linked) {
      return const SubPage(
        title: 'Shared expenses.',
        children: [
          EmptyState(
            title: 'Not linked',
            message: 'Shared expenses appear once you and a partner link.',
          ),
        ],
      );
    }
    final partner = app.link.partnerName!;
    final net = app.sharedBalance;
    final shared = app.sharedTransactions
        .where((t) => t.kind == TransactionKind.expense && t.split != null)
        .toList();
    return SubPage(
      eyebrow: 'Shared expenses',
      title: 'Shared fairly. Kept simple.',
      children: [
        Container(
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: K.netWorth,
            borderRadius: BorderRadius.circular(15),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                net == 0
                    ? 'You are all square'
                    : net > 0
                    ? '$partner owes you'
                    : 'You owe $partner',
                style: TextStyle(color: K.muted, fontSize: 13),
              ),
              const SizedBox(height: 6),
              Text(money(net.abs()), style: K.hero),
              const SizedBox(height: 6),
              Text(
                'Illustrative confirmed expenses only',
                style: TextStyle(color: K.faint, fontSize: 11.5),
              ),
              if (net != 0) ...[
                const SizedBox(height: 14),
                TextButton(
                  onPressed: () => _settle(context, ref, net, partner),
                  style: TextButton.styleFrom(
                    foregroundColor: K.green,
                    padding: EdgeInsets.zero,
                  ),
                  child: const Text('Record settlement →'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 26),
        const SectionTitle(
          'Shared activity',
          subtitle:
              'The full expense is recorded once. Splits show who owes what.',
        ),
        const SizedBox(height: 12),
        KCard(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              for (final (i, t) in shared.indexed)
                TxRow(t, showDivider: i < shared.length - 1),
            ],
          ),
        ),
        const SizedBox(height: 14),
        const Notice(
          'Recording a settlement does not send money or add another '
          'expense. Pending items are excluded from the confirmed amount owed.',
        ),
      ],
    );
  }
}
