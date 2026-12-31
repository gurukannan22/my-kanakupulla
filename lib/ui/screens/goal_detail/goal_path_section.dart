import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/goal_path.dart';
import '../../../domain/gold_investment.dart';
import '../../../domain/gold_price.dart';
import '../../../domain/gold_weight.dart';
import '../../../domain/ledger.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/full_date.dart';
import '../../common/row_actions.dart';
import '../../common/row_inset.dart';
import '../../common/section_title.dart';
import '../../theme.dart';
import '../add_account/add_account_screen.dart';
import '../add_goal/add_goal_screen.dart';

String _payments(int months) => months == 1 ? '1 month' : '$months months';

/// The first line of advice, also shown while a goal is being typed.
String? goalPathLine(Goal goal, GoalPath path, {GoldPrice? price}) {
  String amount(int units) => goal.isGold ? goldWeight(units) : money(units);
  return switch (path.need) {
    GoalNeed.date => null,
    GoalNeed.laterDate => 'The target date has passed.',
    GoalNeed.nothing => 'Your planned payments reach this goal in time.',
    GoalNeed.now =>
      'Set aside ${amount(path.missing)} by ${fullDate(goal.targetDate!)}.',
    GoalNeed.monthly when goal.isGold =>
      'Buy ${goldWeight(path.perMonth)} of gold a month for '
          '${_payments(path.months)}'
          '${price == null ? '' : ', about ${money(_goldInstalment(path, price))} a month today'}.',
    GoalNeed.monthly when path.suitsDeposit =>
      'Put ${money(path.perMonth)} a month in an RD for '
          '${_payments(path.months)}.',
    GoalNeed.monthly =>
      'Set aside ${money(path.perMonth)} a month for ${_payments(path.months)}.',
  };
}

/// What a month's gold costs today, in whole hundreds of rupees.
int _goldInstalment(GoalPath path, GoldPrice price) =>
    (price.costOf(path.perMonth) + 9999) ~/ 10000 * 10000;

/// Suggests how to reach [goal] in time and starts that plan.
class GoalPathSection extends ConsumerWidget {
  const GoalPathSection(this.goal, {super.key});
  final Goal goal;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    // Only a gold goal needs the price, so others never ask for it.
    final price = goal.isGold ? ref.watch(goldPriceProvider).value : null;
    final paise = goal.targetDate == null
        ? 0
        : app.plannedForGoal(goal, goal.targetDate!);
    final path = goalPath(
      goal,
      DateTime.now(),
      planned: goal.isGold ? price?.weightFor(paise) ?? 0 : paise,
    );
    if (path == null) return const SizedBox.shrink();
    final monthly = path.need == GoalNeed.monthly;
    final personal = goal.workspaceId == 'me';
    void start(String type, int amountPaise) => openAddAccount(
      context,
      initialType: type,
      investmentsOnly: true,
      initiallyTogether: false,
      forGoal: (
        id: goal.id,
        amountPaise: amountPaise,
        maturity: type == 'rd' ? path.until : null,
      ),
    );
    final notes = [
      if (path.need == GoalNeed.date)
        'Add a target date to see how much to put in each month.'
      else if (app.showBalance)
        goalPathLine(goal, path, price: price)!
      else
        'Show amounts to see what to put in each month.',
      if (monthly && app.showBalance) ...[
        if (path.planned > 0)
          'This comes on top of the payments you already planned.',
        if (!goal.isGold && path.suitsDeposit)
          'Interest could add about '
              '${money(depositInterestEstimate(path.perMonth, path.months) ~/ 100 * 100)}'
              ' before tax, if the bank pays ${assumedDepositRate ~/ 100}% a year.',
        if (!goal.isGold && path.suitsFund)
          'With this much time, a mutual fund SIP may grow faster. Its value '
              'can also fall.',
        if (goal.isGold) 'The cost changes with the gold price.',
      ],
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: K.s3),
        const SectionTitle('How to reach it'),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: RowInset.of(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (i, note) in notes.indexed)
                Padding(
                  padding: const EdgeInsets.only(bottom: K.s2),
                  child: Text(note, style: i == 0 ? K.bodyStrong : K.small),
                ),
              if (path.need == GoalNeed.date || path.need == GoalNeed.laterDate)
                RowActions(
                  children: [
                    TextButton(
                      onPressed: () => openAddGoal(context, existing: goal),
                      child: const Text('Set target date'),
                    ),
                  ],
                )
              else if (monthly && personal && app.showBalance)
                RowActions(
                  strong: true,
                  children: [
                    if (goal.isGold)
                      TextButton(
                        onPressed: () => start(
                          GoldInvestmentType.digital.icon,
                          price == null ? 0 : _goldInstalment(path, price),
                        ),
                        child: const Text('Plan digital gold'),
                      )
                    else if (path.suitsDeposit)
                      TextButton(
                        onPressed: () => start('rd', path.perMonth),
                        child: const Text('Plan this RD'),
                      ),
                    if (!goal.isGold && path.suitsFund)
                      TextButton(
                        onPressed: () => start('mutualFund', path.perMonth),
                        child: const Text('Plan a SIP'),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ],
    );
  }
}
