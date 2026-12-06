import 'package:flutter/material.dart';

import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../common/amount_dialog.dart';
import '../../common/app_scope.dart';
import '../../common/device_scope.dart';
import '../../common/empty_state.dart';
import '../../common/k_card.dart';
import '../../common/sub_page.dart';
import '../plan_editor/plan_editor.dart';
import 'plan_presentation.dart';

class PlannerScreen extends StatelessWidget {
  const PlannerScreen(this.type, {super.key});
  final PlanType type;
  @override
  Widget build(BuildContext context) {
    final device = DeviceScope.maybeOf(context)?.services;
    final app = AppScope.of(context);
    final items = app.items.where((i) => i.type == type).toList()
      ..sort(
        (a, b) =>
            (a.date ?? DateTime(9999)).compareTo(b.date ?? DateTime(9999)),
      );
    void edit([PlannerItem? item]) => Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => PlanEditor(type, existing: item)),
    );
    return SubPage(
      eyebrow: app.together ? 'Together' : null,
      title: planLabels[type]!,
      children: [
        if (type == PlanType.bill)
          Text(
            'Outstanding next payments · ${planAmount(items.where((i) => !i.done).fold(0, (s, i) => s + i.amount))}',
          ),
        if (items.isEmpty)
          EmptyState(
            title: 'No entries yet',
            message:
                'Add your first item in ${planLabels[type]!.toLowerCase()} to track it here.',
            icon: Icons.event_note_outlined,
            actionLabel: 'Add entry',
            onAction: () => edit(),
          ),
        for (final item in items)
          KCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                ListTile(
                  onTap: () => edit(item),
                  title: Text(item.title),
                  subtitle: Text(
                    [
                      if (item.repaymentCardId case final cardId?)
                        app.activeAccounts
                                .where((a) => a.id == cardId)
                                .firstOrNull
                                ?.name ??
                            'Credit card unavailable',
                      if (item.cycleStart != null)
                        'Cycle from ${calendarDate(item.cycleStart!)}',
                      if (item.date != null)
                        '${type == PlanType.card ? 'Due ' : ''}${calendarDate(item.date!)}',
                      if (item.isTransfer) 'Transfer',
                      if (item.amount != 0) planAmount(item.amount),
                      if (type == PlanType.investment)
                        'Gain / loss ${planAmount(item.amount - item.basis)}',
                      if (type == PlanType.loan)
                        'Principal ${planAmount(item.amount)} · Interest ${planAmount(item.basis)}',
                      if (item.note.isNotEmpty) item.note,
                      if (item.done) 'Completed',
                    ].join(' · '),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: const Icon(Icons.chevron_right),
                ),
                if (!item.done &&
                    item.date != null &&
                    [
                      PlanType.bill,
                      PlanType.card,
                      PlanType.loan,
                      PlanType.warranty,
                    ].contains(type))
                  TextButton.icon(
                    icon: const Icon(Icons.notifications_outlined),
                    label: const Text('Remind on due date'),
                    onPressed: () async {
                      final messenger = ScaffoldMessenger.of(context);
                      try {
                        final ok =
                            (await device?.scheduleReminder(item)) ?? false;
                        messenger.showSnackBar(
                          SnackBar(
                            content: Text(
                              ok ? 'Reminder set for around 9 am.' : 'Choose a future date and allow notifications.',
                            ),
                          ),
                        );
                      } catch (_) {
                        messenger.showSnackBar(
                          const SnackBar(
                            content: Text('Could not schedule this reminder.'),
                          ),
                        );
                      }
                    },
                  ),
                if (type == PlanType.investment && item.account.isNotEmpty)
                  TextButton(
                    onPressed: () {
                      final ok = app.applyValuation(item);
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? 'Investment account updated'
                                : 'No valuation adjustment needed',
                          ),
                        ),
                      );
                    },
                    child: const Text('Apply valuation to account'),
                  ),
                if ((type == PlanType.loan || type == PlanType.card) &&
                    !item.done)
                  TextButton(
                    onPressed: () async {
                      final card = type == PlanType.card;
                      final liabilities = app.repaymentDestinations(type);
                      final cardId = item.repaymentCardId;
                      final boundCard = liabilities
                          .where((a) => a.id == cardId)
                          .firstOrNull;
                      if (cardId != null && boundCard == null) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Restore the original credit card in Accounts before recording another repayment.',
                            ),
                          ),
                        );
                        return;
                      }
                      final assets = app.activeAccounts
                          .where((a) => a.kind == AccountKind.asset)
                          .toList();
                      if (liabilities.isEmpty || assets.isEmpty) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              card
                                  ? 'Add a credit card and a payment account in Accounts first.'
                                  : 'Add a liability and payment account in Accounts first.',
                            ),
                          ),
                        );
                        return;
                      }
                      String? from = !card || assets.length == 1
                          ? assets.first.id
                          : null;
                      // Legacy statements remain unbound until the first
                      // confirmed repayment. Never guess from list order.
                      String? to = card ? boundCard?.id : liabilities.first.id;
                      final ok = await showDialog<bool>(
                        context: context,
                        builder: (ctx) => StatefulBuilder(
                          builder: (_, update) => AlertDialog(
                            scrollable: true,
                            title: const Text('Record repayment'),
                            content: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                if (card) ...[
                                  const Text(
                                    'This creates a new transfer. If the payment is already in Activity, don’t record it again.',
                                  ),
                                  const SizedBox(height: 12),
                                ],
                                DropdownButtonFormField<String>(
                                  isExpanded: true,
                                  initialValue: from,
                                  decoration: const InputDecoration(
                                    labelText: 'Pay from',
                                  ),
                                  items: [
                                    for (final a in assets)
                                      DropdownMenuItem(
                                        value: a.id,
                                        child: Text(
                                          a.name,
                                          maxLines: 2,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (v) => update(() => from = v),
                                ),
                                const SizedBox(height: 12),
                                if (boundCard != null)
                                  Text('Credit card: ${boundCard.name}')
                                else
                                  DropdownButtonFormField<String>(
                                    isExpanded: true,
                                    initialValue: to,
                                    decoration: InputDecoration(
                                      labelText: card
                                          ? 'Credit card'
                                          : 'Credit to',
                                    ),
                                    items: [
                                      for (final a in liabilities)
                                        DropdownMenuItem(
                                          value: a.id,
                                          child: Text(
                                            a.name,
                                            maxLines: 2,
                                            overflow: TextOverflow.ellipsis,
                                          ),
                                        ),
                                    ],
                                    onChanged: (v) => update(() => to = v),
                                  ),
                              ],
                            ),
                            actions: [
                              TextButton(
                                onPressed: () => Navigator.pop(ctx),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: from == null || to == null
                                    ? null
                                    : () => Navigator.pop(ctx, true),
                                child: const Text('Continue'),
                              ),
                            ],
                          ),
                        ),
                      );
                      final source = from, destination = to;
                      if (ok != true ||
                          !context.mounted ||
                          source == null ||
                          destination == null) {
                        return;
                      }
                      final p = await amountDialog(
                        context,
                        'Payment amount',
                        maximum:
                            item.amount +
                            (type == PlanType.loan ? item.basis : 0),
                      );
                      if (p != null && context.mounted) {
                        final recorded = app.repay(
                          item,
                          p,
                          source,
                          destination,
                        );
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              recorded ? 'Repayment recorded' : 'No repayment was recorded. Check the statement and payment accounts.',
                            ),
                          ),
                        );
                      }
                    },
                    child: const Text('Record repayment'),
                  ),
                if (type == PlanType.shopping)
                  CheckboxListTile(
                    title: const Text('Purchased'),
                    value: item.done,
                    onChanged: (_) => app.saveItem(item.advance()),
                  ),
                if ((type == PlanType.bill && !item.done) ||
                    type == PlanType.template)
                  TextButton(
                    onPressed: () {
                      final ok = app.recordPlan(item);
                      if (ok && type == PlanType.bill) {
                        device?.cancelReminder(item).catchError((_) {});
                      }
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            ok
                                ? (item.isTransfer
                                      ? 'Transfer recorded'
                                      : 'Expense recorded')
                                : 'Check the payment accounts',
                          ),
                        ),
                      );
                    },
                    child: Text(
                      item.isTransfer
                          ? 'Record transfer'
                          : type == PlanType.bill
                          ? 'Record payment'
                          : 'Use template',
                    ),
                  ),
              ],
            ),
          ),
        if (items.isNotEmpty)
          FilledButton.icon(
            onPressed: () => edit(),
            icon: const Icon(Icons.add),
            label: const Text('Add entry'),
          ),
      ],
    );
  }
}
