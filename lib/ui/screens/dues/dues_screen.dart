import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../application/dues.dart';
import '../../../domain/dues.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/account_identity.dart';
import '../../common/add_action.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/full_date.dart';
import '../../common/header_block.dart';
import '../../common/notice.dart';
import '../../common/page_tint.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../common/segment_gap.dart';
import '../../common/sub_page.dart';
import '../../common/menu_row.dart';
import '../../theme.dart';
import '../account_detail/edit_account_screen.dart';
import '../entry_form/entry_form_screen.dart';
import '../explore/app_features.dart';
import '../plan_editor/plan_editor.dart';
import '../planner/payment_shortfall.dart';
import '../planner/plan_card.dart';
import '../planner/record_planned_payment_button.dart';
import '../planner/upcoming_bill.dart';
import '../month_plan/month_plan_screen.dart';
import '../trackers/tracker_detail_screen.dart';
import '../trackers/tracker_payment_sheet.dart';
import 'payday_line.dart';

/// Everything to pay in the next 30 days in one list: cards, planned payments
/// and gold loan renewals, late ones first.
class DuesScreen extends ConsumerWidget implements TintedPage {
  const DuesScreen({super.key});

  @override
  Color pageTint(BuildContext context) => AppFeature.dues.color;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final now = DateTime.now();
    final today = DateUtils.dateOnly(now);
    final dues = app.duesWithin(30, now: now);
    final total = dues.fold(0, (sum, d) => sum + (d.amount ?? 0));
    final late = dues.where((d) => paymentIsLate(d.date, today)).length;
    final weekEnd = DateTime(today.year, today.month, today.day + 7);
    final cards = [
      for (final a in app.activeAccounts)
        if (a.icon == 'card') a,
    ];
    final undated = [
      for (final c in cards)
        if (c.cardDetails?.paymentDue == null) c,
    ];
    final nearLimit = [
      for (final c in cards)
        if (c.cardDetails?.isLowAvailable(
              accountBalance(c, app.transactions),
            ) ??
            false)
          c.name,
    ];
    final groups = [
      (
        'Late',
        [
          for (final d in dues)
            if (paymentIsLate(d.date, today)) d,
        ],
      ),
      (
        'This week',
        [
          for (final d in dues)
            if (!paymentIsLate(d.date, today) &&
                DateUtils.dateOnly(d.date).isBefore(weekEnd))
              d,
        ],
      ),
      (
        'Later',
        [
          for (final d in dues)
            if (!DateUtils.dateOnly(d.date).isBefore(weekEnd)) d,
        ],
      ),
    ];
    void add() => pushPage(context, const PlanEditor(PlanType.bill));
    final till = app.showBalance ? app.moneyTillPayday(now) : null;
    final warnings = app.paymentShortfalls();
    final words = till == null
        ? null
        : paydayWords(
            till,
            accountShort: !sameShortfall(till, warnings.firstOrNull, now),
          );

    return SubPage(
      title: AppFeature.dues.title,
      hero: dues.isEmpty
          ? null
          : HeaderFigure(
              label: late == 0 ? 'Next 30 days' : 'Late and next 30 days',
              figure: Text(
                app.showBalance ? money(total) : K.masked,
                style: K.heroAmount,
              ),
              note: [
                '${dues.length} payment${dues.length == 1 ? '' : 's'}',
                if (late > 0) '$late late',
                if (dues.any((d) => d.estimated)) 'some estimated',
              ].join(', '),
            ),
      add: AddAction(
        label: 'Add',
        tooltip: 'Add planned payment',
        onPressed: add,
      ),
      children: [
        if (till != null && words != null)
          Padding(
            padding: const EdgeInsets.only(bottom: K.s3),
            child: Notice(
              '${words.title}. ${words.note}',
              tone: till.left < 0 || till.short != null ? K.noticeWarn : null,
              icon: Icons.account_balance_wallet_outlined,
            ),
          ),
        ShortfallSummary(warnings),
        if (nearLimit.isNotEmpty && app.showBalance)
          Padding(
            padding: const EdgeInsets.only(bottom: K.s3),
            child: Notice(
              '${nearLimit.join(', ')}: little credit left',
              tone: K.noticeWarn,
              icon: Icons.warning_amber_rounded,
            ),
          ),
        if (dues.isEmpty)
          EmptyState(
            title: 'Nothing due in 30 days',
            message: undated.isEmpty
                ? 'Add rent, EMIs and bills to see them here before their date.'
                : 'Add a due date to your cards, and your rent, EMIs and bills.',
            icon: AppFeature.dues.icon,
            actionLabel: 'Add planned payment',
            onAction: add,
          ),
        for (final (title, list) in groups)
          if (list.isNotEmpty) ...[
            SectionTitle(title, note: '${list.length}'),
            ...divided([for (final due in list) DueRow(due)]),
            const SizedBox(height: K.s4),
          ],
        if (undated.isNotEmpty) ...[
          const SectionTitle(
            'Cards without a due date',
            subtitle: 'Set it once and it repeats every month',
          ),
          for (final card in undated)
            MenuRow(
              icon: Icons.credit_card_rounded,
              leading: AccountBadge(card, size: 42, radius: K.s3),
              title: card.name,
              subtitle: 'Add due date',
              onTap: () => pushPage(context, EditAccountScreen(account: card)),
            ),
        ],
      ],
    );
  }
}

bool paymentIsLate(DateTime date, DateTime today) =>
    DateUtils.dateOnly(date).isBefore(today);

/// One planned payment with its buttons. A reminder opens it, and with [pay]
/// it starts recording the payment.
class DuePaymentScreen extends ConsumerStatefulWidget implements TintedPage {
  const DuePaymentScreen(this.id, {super.key, this.pay = false});
  final String id;
  final bool pay;

  @override
  Color pageTint(BuildContext context) => AppFeature.dues.color;

  @override
  ConsumerState<DuePaymentScreen> createState() => _DuePaymentState();
}

class _DuePaymentState extends ConsumerState<DuePaymentScreen> {
  PlannerItem? get _item => ref
      .read(bookControllerProvider)
      .items
      .where((i) => i.id == widget.id)
      .firstOrNull;

  @override
  void initState() {
    super.initState();
    if (!widget.pay) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final item = _item;
      if (!mounted || item == null || item.done) return;
      if (item.type == PlanType.bill) {
        recordPlannedPayment(context, ref, item);
      } else {
        recordPlanRepayment(context, ref.read(bookControllerProvider), item);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.watch(bookStateProvider);
    final item = _item;
    return SubPage(
      title: 'Payment',
      children: [
        if (item == null)
          const EmptyState(
            title: 'This payment is gone',
            message: 'It was deleted, or belongs to another book.',
          )
        else ...[
          PlanCard(item),
          if (item.done)
            const Notice('This payment is complete.')
          else if (item.repeats)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
              child: Text(
                'After you record it, the date moves to ${fullDate(item.advance().date!)}.',
                style: K.small,
              ),
            ),
        ],
      ],
    );
  }
}

/// Opens a tapped reminder. Paid on a payment that was recorded meanwhile only
/// shows it, so nothing is saved twice.
Future<void> openReminder(
  BuildContext context,
  AppController app,
  ({String id, DateTime on, bool pay}) reminder,
) async {
  final id = reminder.id;
  // Reminders cover both books, so show the one this payment is in.
  final space = app.linked && app.itemsFor('together').any((i) => i.id == id)
      ? 'together'
      : 'me';
  if (app.workspace != space) app.setWorkspace(space);
  if (id.startsWith(cardReminderPrefix)) {
    final cardId = id.substring(cardReminderPrefix.length);
    final due = app
        .cardDuesOn(DateTime.now())
        .where((d) => d.card.id == cardId)
        .firstOrNull;
    if (due == null) return;
    if (reminder.pay && due.amount > 0) {
      await repayCard(context, app, due.card);
      return;
    }
    await pushPage<void>(context, const DuesScreen());
    return;
  }
  if (id.startsWith(monthPlanReminderPrefix)) {
    final key = id.substring(monthPlanReminderPrefix.length);
    final month = DateTime.tryParse('${key.substring(0, 7)}-01');
    await pushPage<void>(context, MonthPlanScreen(month: month));
    return;
  }
  final item = app.items.where((i) => i.id == id).firstOrNull;
  if (item == null) {
    // A pledge renewal, or a payment that is gone.
    await pushPage<void>(context, const DuesScreen());
    return;
  }
  final pay =
      reminder.pay &&
      !item.done &&
      item.date != null &&
      !DateUtils.dateOnly(item.date!).isAfter(reminder.on);
  if (item.isTracked) {
    final detail = pushPage<void>(context, TrackerDetailScreen(id));
    if (pay) await payTracked(context, item);
    await detail;
    return;
  }
  await pushPage<void>(context, DuePaymentScreen(id, pay: pay));
}

/// Asks to allow notifications once a card has a due date. Refreshing the
/// reminders later keeps only the ones for cards with something to pay.
void remindAboutCard(WidgetRef ref, String cardId) {
  final due = ref
      .read(bookControllerProvider)
      .cardDuesOn(DateTime.now(), space: 'me')
      .where((d) => d.card.id == cardId)
      .firstOrNull;
  if (due == null) return;
  ref
      .read(deviceServicesProvider)
      ?.scheduleReminder(cardReminder(due))
      .ignore();
}

/// Opens the repayment form for a card or loan. A card starts with its
/// estimated bill, and both with the account they are usually paid from.
Future<void> repayCard(
  BuildContext context,
  AppController app,
  LedgerAccount account, {
  int? amountPaise,
}) {
  final today = DateTime.now();
  final due = app
      .cardDuesOn(today)
      .where((d) => d.card.id == account.id)
      .firstOrNull;
  final balance = accountBalanceOn(account, app.transactions, today);
  return openEntryForm(
    context,
    EntryKind.transfer,
    accountId: app.usualPayerOf(account),
    toAccountId: account.id,
    // Shown amounts are hidden for a reason, so the owner types it then.
    amountPaise: account.icon != 'card' || !app.showBalance
        ? null
        : amountPaise ??
              switch (due) {
                final due? when due.amount > 0 => due.amount,
                _ => balance < 0 ? -balance : null,
              },
  );
}
