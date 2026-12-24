import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/account_identity.dart';
import '../../common/amount_field.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/calendar_date_field.dart';
import '../../common/control_animation.dart';
import '../../common/keyboard_motion.dart';
import '../../common/full_date.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';

/// Records one payment for a tracked item. Returns true when it was saved.
Future<bool> payTracked(BuildContext context, PlannerItem item) async =>
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (_) => _PaymentSheet(item),
    ) ??
    false;

class _PaymentSheet extends ConsumerStatefulWidget {
  const _PaymentSheet(this.item);
  final PlannerItem item;

  @override
  ConsumerState<_PaymentSheet> createState() => _PaymentSheetState();
}

class _PaymentSheetState extends ConsumerState<_PaymentSheet> {
  final _form = GlobalKey<FormState>();
  late final _amount = TextEditingController(
    text: widget.item.amount > 0 ? rupeeInput(widget.item.amount) : '',
  );
  late var _account = widget.item.account;
  DateTime _paidOn = DateUtils.dateOnly(DateTime.now());
  String? _error;

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  PlannerItem _with({required int amount, required String account}) =>
      PlannerItem.fromJson({
        ...widget.item.toJson(),
        'amount': amount,
        'account': account,
      });

  void _save(AppController app, {LedgerTransaction? match}) {
    final amount = match?.amountPaise ?? parseRupees(_amount.text) ?? 0;
    // The latest price becomes the expected one, so the totals follow it.
    final updated = _with(amount: amount, account: _account);
    app.saveItem(updated);
    final stored = app.items.where((i) => i.id == updated.id).firstOrNull;
    final ok =
        stored != null &&
        app.recordPlan(
          stored,
          match: match,
          paidOn: match == null ? _paidOn : null,
          recordSeparately: match == null,
        );
    if (!ok) {
      setState(() => _error = 'Could not record this. Check the account.');
      return;
    }
    final next = app.items.where((i) => i.id == updated.id).firstOrNull;
    final device = ref.read(deviceServicesProvider);
    if (next != null && !next.done && next.payment.remindDays != null) {
      device?.scheduleReminder(next).ignore();
    } else {
      device?.cancelReminder(updated).ignore();
    }
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final item = widget.item;
    final accounts = app
        .paymentAccountsFor(item.workspace, paying: true)
        .toList();
    final amount = parseRupees(_amount.text) ?? 0;
    final matches = _account.isEmpty || amount <= 0
        ? const <LedgerTransaction>[]
        : app.plannedTransferMatches(_with(amount: amount, account: _account));
    final stock = item.payment.stock;
    return KeyboardPadding(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(K.s5, 0, K.s5, K.s5),
        child: Form(
          key: _form,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                stock == null ? 'Paid ${item.title}' : 'Bought ${item.title}',
                style: K.h2,
              ),
              if (stock != null) ...[
                const SizedBox(height: K.s1),
                Text(
                  'Adds ${quantityText(stock.pack)}'
                  '${stock.unit.isEmpty ? '' : ' ${stock.unit}'}.',
                  style: K.small,
                ),
              ],
              const SizedBox(height: K.s4),
              AmountField(
                controller: _amount,
                labelText: 'Amount paid',
                onChanged: (_) => setState(() {}),
                validator: (v) => (parseRupees(v ?? '') ?? 0) <= 0
                    ? 'Enter the amount.'
                    : null,
              ),
              const SizedBox(height: K.s3),
              SheetSelectField<String>(
                value: accounts.any((a) => a.id == _account) ? _account : null,
                labelText: 'Paid from',
                hintText: 'Choose an account',
                options: [
                  for (final a in accounts)
                    SheetSelectOption(
                      value: a.id,
                      label: a.name,
                      searchText: a.bankDetails?.bankName,
                      child: AccountLabel(a),
                    ),
                ],
                onChanged: (v) => setState(() {
                  _account = v ?? '';
                  _error = null;
                }),
              ),
              const SizedBox(height: K.s3),
              CalendarDateField(
                label: 'Paid on',
                value: _paidOn,
                lastDate: DateUtils.dateOnly(DateTime.now()),
                onSelected: (v) => setState(() => _paidOn = v),
              ),
              if (matches.isNotEmpty) ...[
                const SizedBox(height: K.s5),
                Text('Already in Records?', style: K.title),
                const SizedBox(height: K.s1),
                Text(
                  'Use it instead of adding the payment twice.',
                  style: K.small,
                ),
                for (final m in matches.take(3))
                  ListTile(
                    title: Text(
                      m.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(fullDate(m.date)),
                    trailing: TextButton(
                      onPressed: () => _save(app, match: m),
                      child: const Text('Use this'),
                    ),
                  ),
              ],
              if (_error case final error?) ...[
                const SizedBox(height: K.s3),
                Text(error, style: K.small.copyWith(color: K.destructive)),
              ],
              const SizedBox(height: K.s5),
              FilledButton(
                onPressed: () {
                  if (!_form.currentState!.validate()) return;
                  if (!accounts.any((a) => a.id == _account)) {
                    setState(
                      () => _error = 'Choose the account you paid from.',
                    );
                    return;
                  }
                  _save(app);
                },
                child: const Text('Save payment'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
