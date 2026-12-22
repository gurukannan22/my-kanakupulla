import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/confirm_removal.dart';
import '../../common/detail_row.dart';
import '../../common/full_date.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../common/k_progress.dart';
import '../../common/money_label.dart';
import '../../common/notice.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../common/sub_page.dart';
import '../../common/tx_row.dart';
import '../../theme.dart';
import '../planner/plan_presentation.dart';
import 'tracker_form.dart';
import 'tracker_payment_sheet.dart';
import 'tracker_presentation.dart';

class TrackerDetailScreen extends ConsumerWidget {
  const TrackerDetailScreen(this.id, {super.key});
  final String id;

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
    final kind = item.trackerKind!;
    final stock = item.payment.stock;
    final payments = app.paymentsForPlan(item);
    final total = payments.fold(0, (sum, t) => sum + t.amountPaise);
    final account = app.accounts.where((a) => a.id == item.account).firstOrNull;
    final running =
        status != TrackerStatus.stopped && status != TrackerStatus.dateNeeded;
    final buy = stock != null;

    void edit() => pushPage(context, TrackerForm(existing: item));
    void say(String text) => ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
    PlannerItem? stored() =>
        app.items.where((i) => i.id == item.id).firstOrNull;

    Future<void> pay() async {
      if (!await payTracked(context, item) || !context.mounted) return;
      final next = stored();
      say(
        next == null || next.done
            ? 'Payment saved.'
            : 'Payment saved. Next: ${fullDate(next.date!)}.',
      );
    }

    void skip() {
      if (!item.repeats) return edit();
      if (!app.advancePlan(item, on: buy ? today : null)) return;
      final next = stored();
      if (next != null) _syncReminder(ref, next);
      say(
        next == null || next.done
            ? 'Finished.'
            : 'Moved to ${fullDate(next.date!)}. No payment added.',
      );
    }

    return SubPage(
      title: item.title,
      actions: [
        IconButton(
          tooltip: 'Edit',
          onPressed: edit,
          icon: const Icon(Icons.edit_outlined),
        ),
        PopupMenuButton<String>(
          tooltip: 'More',
          onSelected: (choice) async {
            if (choice == 'delete') {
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
            } else if (choice == 'stop') {
              _stop(ref, app, item, true);
              say('Stopped. Its history is kept.');
            }
          },
          itemBuilder: (_) => [
            if (running)
              const PopupMenuItem(value: 'stop', child: Text('Stop tracking')),
            const PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ],
      children: [
        KCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  IconSquare(
                    trackerIcon(item.payment.preset),
                    tone: trackerTone(kind),
                    size: 44,
                    radius: K.rMd,
                  ),
                  const SizedBox(width: K.s3),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(trackerHeadline(item, today), style: K.h3),
                        if (trackerDateLine(item, today) case final line?)
                          Text(
                            line,
                            style: K.small.copyWith(
                              color: trackerStatusColor(status),
                            ),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
              if (stock != null) ...[
                const SizedBox(height: K.s4),
                KProgress(
                  (stock.leftOn(today) /
                          (stock.pack > stock.left ? stock.pack : stock.left))
                      .clamp(0, 1)
                      .toDouble(),
                ),
                const SizedBox(height: K.s2),
                Text(
                  '${quantityWithUnit(stock.leftOn(today), stock.unit)} left, '
                  '${quantityText(stock.perDay)} used each day',
                  style: K.small,
                ),
              ],
              const SizedBox(height: K.s4),
              if (running)
                FilledButton(
                  onPressed: item.amount == 0 && kind == TrackerKind.renewal
                      ? skip
                      : pay,
                  child: Text(
                    buy
                        ? 'I bought more'
                        : item.amount == 0 && kind == TrackerKind.renewal
                        ? 'Renewed'
                        : 'Mark as paid',
                  ),
                )
              else if (status == TrackerStatus.dateNeeded)
                FilledButton(onPressed: edit, child: const Text('Add the date'))
              else
                FilledButton(
                  onPressed: () => _stop(ref, app, item, false),
                  child: const Text('Start again'),
                ),
              if (running) ...[
                const SizedBox(height: K.s1),
                TextButton(
                  onPressed: buy ? edit : skip,
                  child: Text(
                    buy
                        ? 'Correct the count'
                        : item.repeats
                        ? 'Skip this time'
                        : 'Set a new date',
                  ),
                ),
              ],
            ],
          ),
        ),
        if (item.payment.autoPay && running) ...[
          const SizedBox(height: K.s3),
          Notice(
            item.daysUntilDue(today)! > 1
                ? 'You are charged automatically. To stop it, cancel the '
                      'mandate before ${fullDate(item.date!)}.'
                : 'You are charged automatically. Check that you still use it.',
            icon: Icons.autorenew_rounded,
          ),
        ],
        const SizedBox(height: K.s4),
        KCard(
          child: Column(
            children: [
              if (item.amount > 0)
                DetailRow(
                  buy ? 'One refill' : 'Amount',
                  app.showBalance ? planAmount(item.amount) : K.masked,
                ),
              if (cadenceLabel(item) case final label? when !buy)
                DetailRow('Paid', label),
              if (item.yearlyCost > 0)
                DetailRow(
                  'Cost in a year',
                  app.showBalance
                      ? 'About ${planAmount(_rupees(item.yearlyCost))}'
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
            ],
          ),
        ),
        if (payments.isNotEmpty) ...[
          const SizedBox(height: K.s6),
          Row(
            children: [
              const Expanded(child: SectionTitle('Payments')),
              MoneyLabel(planAmount(total), style: K.title),
            ],
          ),
          const SizedBox(height: K.s2),
          KCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, t) in payments.take(12).indexed)
                  TxRow(t, showDivider: i < payments.length - 1 && i < 11),
              ],
            ),
          ),
          if (payments.length > 12)
            Padding(
              padding: const EdgeInsets.only(top: K.s2),
              child: Text(
                '${payments.length - 12} older payments are in Records.',
                style: K.small,
              ),
            ),
        ],
      ],
    );
  }

  static void _stop(
    WidgetRef ref,
    AppController app,
    PlannerItem item,
    bool stopped,
  ) {
    app.setPlanStopped(item, stopped: stopped);
    final next = app.items.where((i) => i.id == item.id).firstOrNull;
    if (next != null) _syncReminder(ref, next);
  }

  static void _syncReminder(WidgetRef ref, PlannerItem item) {
    final device = ref.read(deviceServicesProvider);
    if (item.done || item.payment.remindDays == null) {
      device?.cancelReminder(item).ignore();
    } else {
      device?.scheduleReminder(item).ignore();
    }
  }
}

int _rupees(int paise) => (paise / 100).round() * 100;
