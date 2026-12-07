import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/ledger.dart';
import '../../../domain/planned_payment.dart';
import '../../../domain/planner.dart';
import '../../common/book_scope.dart';
import '../../common/detail_row.dart';
import '../../common/k_card.dart';
import '../../theme.dart';
import '../record_editor/transaction_details.dart';

class RdProgressCard extends ConsumerWidget {
  const RdProgressCard({super.key, required this.account});

  final LedgerAccount account;

  int? _remaining(PlannerItem? plan, DateTime? maturity) {
    if (plan == null) return null;
    if (maturity == null) return plan.payment.paymentsLeft;
    var cursor = plan;
    var count = 0;
    while (!cursor.done &&
        cursor.date != null &&
        !paymentDay(cursor.date!).isAfter(paymentDay(maturity))) {
      if (++count > 1200) return null;
      cursor = cursor.advance();
    }
    return count;
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final progress = app.recurringDepositProgress(account, DateTime.now());
    final paid = progress.instalments.length;
    final dates = MaterialLocalizations.of(context);
    final payout = app.depositPayout(account);
    final schedule = app.investmentPayments(account).firstOrNull;
    final remaining = _remaining(schedule, app.accountMaturity(account));
    final interest = progress.interestPaise;
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('RD instalments', style: K.bodyStrong),
          DetailRow('Paid', '$paid recorded'),
          if (remaining != null && paid + remaining > 0) ...[
            LinearProgressIndicator(
              value: paid / (paid + remaining),
              semanticsLabel: 'RD instalments recorded',
              semanticsValue: '$paid of ${paid + remaining}',
            ),
            DetailRow('Remaining', '$remaining'),
          ],
          if (app.showBalance) ...[
            if (schedule != null && schedule.interval == 1)
              DetailRow('Monthly instalment', money(schedule.amount)),
            DetailRow(
              'Principal paid',
              money(progress.principalPaise, showPaise: true),
            ),
            if (payout == null && interest != null) ...[
              DetailRow('Estimated interest', money(interest, showPaise: true)),
              DetailRow(
                'Estimated value',
                money(progress.principalPaise + interest, showPaise: true),
              ),
              Text(
                'Simple-interest estimate on dated instalments. '
                'Your bank may calculate interest differently.',
                style: K.small,
              ),
            ],
          ],
          if (paid > 0)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: const Text('Instalment timeline'),
              children: [
                for (final entry in progress.instalments)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(dates.formatMediumDate(entry.record.date)),
                    subtitle: Text(entry.record.title),
                    trailing: app.showBalance
                        ? Text(money(entry.principalPaise))
                        : null,
                    onTap: () => showTransactionDetails(context, entry.record),
                  ),
              ],
            )
          else
            const Text('Confirmed deposits will appear here.'),
        ],
      ),
    );
  }
}
