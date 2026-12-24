import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../explore/app_features.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/confirm_removal.dart';
import '../../common/detail_row.dart';
import '../../common/full_date.dart';
import '../../common/notice.dart';
import '../../common/section_title.dart';
import '../../common/sub_page.dart';
import '../../common/tx_row.dart';
import '../../theme.dart';
import '../planner/plan_presentation.dart';
import 'stock_meter.dart';
import 'tracker_actions.dart';
import 'tracker_presentation.dart';
import '../../common/page_tint.dart';
import '../../common/soft_button.dart';
import '../../common/adaptive_pair.dart';
import '../../common/header_block.dart';
import '../../common/segment_gap.dart';

class TrackerDetailScreen extends ConsumerWidget implements TintedPage {
  const TrackerDetailScreen(this.id, {super.key});
  final String id;

  @override
  Color pageTint(BuildContext context) {
    final item = ProviderScope.containerOf(
      context,
      listen: false,
    ).read(bookControllerProvider).items.where((i) => i.id == id).firstOrNull;
    return item == null ? AppFeature.trackers.color : planTint(item);
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final item = app.items.where((i) => i.id == id).firstOrNull;
    if (item == null || !item.isTracked) {
      return const SubPage(
        title: 'Not found',
        children: [Text('This item was deleted.')],
      );
    }
    final today = DateUtils.dateOnly(DateTime.now());
    final status = item.trackerStatus(today);
    final stock = item.payment.stock;
    final payments = app.paymentsForPlan(item);
    final total = payments.fold(0, (sum, t) => sum + t.amountPaise);
    final account = app.accounts.where((a) => a.id == item.account).firstOrNull;
    final running =
        status != TrackerStatus.stopped && status != TrackerStatus.dateNeeded;
    final buy = stock != null;

    final change = priceChange(item, payments);

    Future<void> delete() async {
      final ok = await confirmRemoval(
        context,
        title: 'Delete ${item.title}?',
        message: payments.isEmpty
            ? 'It will no longer be tracked.'
            : 'It will no longer be tracked. '
                  'Its payments stay in Records.',
      );
      if (!ok || !context.mounted) return;
      ref.read(deviceServicesProvider)?.cancelReminder(item).ignore();
      Navigator.pop(context);
      app.removeItem(item.id);
    }

    final days = stock?.daysLeftOn(today);
    return SubPage(
      title: item.title,
      actions: [
        IconButton(
          tooltip: 'Edit',
          onPressed: () => editTracked(context, item),
          icon: const Icon(Icons.edit_outlined),
        ),
        IconButton(
          tooltip: 'Delete',
          onPressed: delete,
          icon: const Icon(Icons.delete_outline_rounded),
        ),
      ],
      hero: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: HeaderFigure(
              label: days != null && running
                  ? 'Enough for'
                  : trackerHeadline(item, today),
              figure: Text(
                days != null && running
                    ? '$days ${days == 1 ? 'day' : 'days'}'
                    : item.amount > 0
                    ? trackerAmount(item.amount, show: app.showBalance)
                    : 'No cost',
                style: K.heroAmount,
              ),
              note: trackerDateLine(item, today),
            ),
          ),
          const SizedBox(width: K.s3),
          ServiceLogo.forPlan(item, size: 56),
        ],
      ),
      bottom: FilledButton(
        onPressed: () => runTrackerAction(context, ref, item),
        child: Text(trackerActionLabel(item, today)),
      ),
      children: [
        if (stock != null) ...[
          Container(
            padding: const EdgeInsets.all(K.s4),
            decoration: BoxDecoration(
              color: K.soft,
              borderRadius: BorderRadius.circular(K.rMd),
            ),
            child: StockMeter(stock, today: today),
          ),
          const SizedBox(height: K.s3),
        ],
        if (item.payment.autoPay && running) ...[
          Notice(
            item.daysUntilDue(today)! > 1
                ? 'You are charged automatically. To stop it, cancel the '
                      'mandate before ${fullDate(item.date!)}.'
                : 'You are charged automatically. Check that you still use it.',
          ),
          const SizedBox(height: K.s3),
        ],
        if (change != null) ...[
          Notice(
            app.showBalance
                ? 'Your last payment was ${planAmount(change.abs())} '
                      '${change > 0 ? 'more' : 'less'} than the one before.'
                : 'Your last payment was '
                      '${change > 0 ? 'more' : 'less'} than the one before.',
            icon: change > 0
                ? Icons.trending_up_rounded
                : Icons.trending_down_rounded,
          ),
          const SizedBox(height: K.s3),
        ],
        ...divided([
          if (item.amount > 0)
            DetailRow(
              buy ? 'One refill' : 'Amount',
              trackerAmount(item.amount, show: app.showBalance),
            ),
          if (cadenceLabel(item) case final label? when !buy)
            DetailRow('Paid', label),
          if (item.yearlyCost > 0)
            DetailRow(
              'Cost in a year',
              app.showBalance
                  ? 'About ${planAmount(wholeRupees(item.yearlyCost))}'
                  : K.masked,
            ),
          DetailRow('Paid from', account?.name ?? 'Not chosen'),
          DetailRow('Category', item.note),
          DetailRow('Reminder', switch (item.payment.remindDays) {
            null => 'Off',
            0 => 'On the day',
            1 => '1 day before',
            final days => '$days days before',
          }),
        ]),
        if (payments.isNotEmpty) ...[
          const SizedBox(height: K.s4),
          SectionTitle(
            'Payments',
            note:
                '${payments.length} paid · '
                '${trackerAmount(total, show: app.showBalance)}',
          ),
          for (final t in payments.take(12)) TxRow(t),
          if (payments.length > 12)
            Padding(
              padding: const EdgeInsets.only(top: K.s2),
              child: Text(
                '${payments.length - 12} older payments are in Records.',
                style: K.small,
              ),
            ),
        ],
        if (running) ...[
          const SizedBox(height: K.s4),
          AdaptivePair(
            even: true,
            primary: SoftButton(
              onPressed: () => buy
                  ? editTracked(context, item)
                  : skipTracked(context, ref, item),
              icon: buy ? Icons.edit_rounded : Icons.skip_next_rounded,
              label: buy
                  ? 'Correct the count'
                  : item.repeats
                  ? 'Skip this time'
                  : 'Set a new date',
            ),
            secondary: SoftButton(
              onPressed: () => stopTracked(ref, item, stopped: true),
              icon: Icons.pause_rounded,
              label: 'Stop tracking',
            ),
          ),
        ],
      ],
    );
  }
}
