import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/k_progress.dart';
import '../../common/page_tint.dart';
import '../../common/section_title.dart';
import '../../../domain/earlier_instalments.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planned_payment.dart';
import '../../../domain/planner.dart';
import '../../common/book_scope.dart';
import '../../common/detail_row.dart';
import '../../theme.dart';
import '../../common/soft_button.dart';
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
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'RD instalments',
          note: remaining == null || paid + remaining == 0
              ? (before == 0 ? '$paid recorded' : '$paid paid')
              : '$paid of ${paid + remaining}',
        ),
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
        if (remaining != null && paid + remaining > 0) ...[
          _InstalmentGrid(paid: paid, total: paid + remaining),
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
        if (paid > 0) ...[
          const SectionTitle('Instalment timeline'),

          for (final entry in progress.instalments)
            ListTile(
              leading: const _PaidMark(),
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
                leading: const _PaidMark(),
                title: Text(fullDate(date)),
                subtitle: const Text('In the opening balance'),
                trailing: app.showBalance
                    ? Text(money(earlier.amountPaise))
                    : null,
              ),
        ] else
          const Text('Confirmed deposits will appear here.'),
      ],
    );
  }
}

/// One square for each instalment, ticked once paid. Long deposits get a bar.
class _InstalmentGrid extends StatelessWidget {
  const _InstalmentGrid({required this.paid, required this.total});
  final int paid, total;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'RD instalments paid',
    value: '$paid of $total',
    excludeSemantics: true,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(K.rowPad, 0, K.rowPad, K.s2),
      child: total > 60
          ? KProgress(paid / total)
          : LayoutBuilder(
              builder: (context, box) {
                const gap = 6.0;
                final width = (box.maxWidth - gap * 7) / 8;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (var n = 1; n <= total; n++)
                      Container(
                        width: width - .01,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: n <= paid ? context.tint : K.soft,
                          borderRadius: BorderRadius.circular(9),
                        ),
                        child: n <= paid
                            ? const Icon(
                                Icons.check_rounded,
                                size: 16,
                                color: K.onTint,
                              )
                            : Text(
                                '$n',
                                textScaler: TextScaler.noScaling,
                                style: K.label,
                              ),
                      ),
                  ],
                );
              },
            ),
    ),
  );
}

class _PaidMark extends StatelessWidget {
  const _PaidMark();

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 20,
    backgroundColor: context.tint,
    child: const Icon(Icons.check_rounded, color: K.onTint, size: 20),
  );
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
    return Container(
      margin: const EdgeInsets.symmetric(vertical: K.s2),
      padding: const EdgeInsets.all(K.s4),
      decoration: BoxDecoration(
        border: Border.all(color: K.border),
        borderRadius: BorderRadius.circular(K.rSm),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            count == 1
                ? 'Is the $from instalment already paid?'
                : 'Are the $count instalments from $from already paid?',
            style: K.title,
          ),
          Text(
            'Your balance covers ${count == 1 ? 'it' : 'them'}. '
            'The next one is due ${fullDate(suggested.next)}.',
            style: K.small,
          ),
          const SizedBox(height: 8),
          Row(
            spacing: K.s2,
            children: [
              Expanded(
                child: FilledButton(
                  onPressed: () => onAnswer(count),
                  child: const FittedBox(child: Text('Yes, mark paid')),
                ),
              ),
              Expanded(
                child: SoftButton(
                  onPressed: () => onAnswer(0),
                  label: 'Not paid',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
