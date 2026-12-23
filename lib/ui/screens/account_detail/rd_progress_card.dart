import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/earlier_instalments.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planned_payment.dart';
import '../../../domain/planner.dart';
import '../../common/book_scope.dart';
import '../../common/detail_row.dart';
import '../../common/k_card.dart';
import '../../theme.dart';
import '../record_editor/transaction_details.dart';
import '../../common/full_date.dart';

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
    final today = DateTime.now();
    final progress = app.recurringDepositProgress(account, today);
    final earlier = progress.earlier;
    final before = earlier?.count ?? 0;
    final paid = before + progress.instalments.length;
    final suggested = app.suggestedEarlierInstalments(account, today);
    final payout = app.depositPayout(account);
    final schedule = app.investmentPayments(account).firstOrNull;
    final remaining = _remaining(schedule, app.accountMaturity(account));
    final interest = progress.interestPaise;
    return KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('RD instalments', style: K.bodyStrong),
          if (suggested != null)
            _ConfirmEarlier(
              suggested,
              onAnswer: (count) => app.setEarlierInstalments(
                account,
                EarlierInstalments(
                  first: suggested.first,
                  amountPaise: suggested.amountPaise,
                  count: count,
                ),
              ),
            ),
          DetailRow('Paid', before == 0 ? '$paid recorded' : '$paid'),
          if (remaining != null && paid + remaining > 0) ...[
            LinearProgressIndicator(
              value: paid / (paid + remaining),
              semanticsLabel: 'RD instalments paid',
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
                    title: Text(fullDate(entry.record.date)),
                    subtitle: Text(entry.record.title),
                    trailing: app.showBalance
                        ? Text(money(entry.principalPaise))
                        : null,
                    onTap: () => showTransactionDetails(context, entry.record),
                  ),
                if (earlier != null)
                  for (final date in earlier.dates.toList().reversed)
                    ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(fullDate(date)),
                      subtitle: const Text('In the opening balance'),
                      trailing: app.showBalance
                          ? Text(money(earlier.amountPaise))
                          : null,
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

/// Asks once whether the saved balance already holds the instalments that are
/// still listed as due.
class _ConfirmEarlier extends StatelessWidget {
  const _ConfirmEarlier(this.suggested, {required this.onAnswer});

  final EarlierInstalments suggested;
  final ValueChanged<int> onAnswer;

  @override
  Widget build(BuildContext context) {
    final count = suggested.count;
    final from = fullDate(suggested.first);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            count == 1
                ? 'Is the $from instalment already paid?'
                : 'Are the $count instalments from $from already paid?',
            style: K.body,
          ),
          Text(
            'Your balance covers ${count == 1 ? 'it' : 'them'}. '
            'The next one is due ${fullDate(suggested.next)}.',
            style: K.small,
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: [
              FilledButton.tonal(
                onPressed: () => onAnswer(count),
                child: const Text('Yes, mark paid'),
              ),
              TextButton(
                onPressed: () => onAnswer(0),
                child: const Text('Not paid'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
