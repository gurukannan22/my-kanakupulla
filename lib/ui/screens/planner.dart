import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import '../date_fields.dart';
import '../../app_state.dart';
import '../../data/reminders.dart';
import '../../domain/ledger.dart';
import '../../domain/planner.dart';
import '../theme.dart';
import '../widgets.dart';
import 'record_editor.dart';
import 'add_sheet.dart' show parseRupees;

const planLabels = {
  PlanType.bill: 'Bills & subscriptions',
  PlanType.shopping: 'Shopping list',
  PlanType.warranty: 'Warranties',
  PlanType.investment: 'Investment valuations',
  PlanType.loan: 'Debt balances',
  PlanType.card: 'Card statements',
  PlanType.template: 'Expense templates',
  PlanType.rule: 'Category rules',
  PlanType.receipt: 'Receipts',
};

const planIcons = {
  PlanType.bill: Icons.event_repeat_outlined,
  PlanType.shopping: Icons.shopping_bag_outlined,
  PlanType.warranty: Icons.verified_user_outlined,
  PlanType.investment: Icons.trending_up_rounded,
  PlanType.loan: Icons.request_quote_outlined,
  PlanType.card: Icons.credit_card_outlined,
  PlanType.template: Icons.copy_all_outlined,
  PlanType.rule: Icons.category_outlined,
  PlanType.receipt: Icons.receipt_outlined,
};
String planAmount(int amount) => money(amount, showPaise: amount % 100 != 0);
String calendarDate(DateTime date) => date.toIso8601String().substring(0, 10);

class PlannerScreen extends StatelessWidget {
  const PlannerScreen(this.type, {super.key});
  final PlanType type;
  @override
  Widget build(BuildContext context) {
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
                        final ok = await remind(item);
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
                        cancelReminder(item).catchError((_) {});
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

class PlanEditor extends StatefulWidget {
  const PlanEditor(this.type, {super.key, this.existing});
  final PlanType type;
  final PlannerItem? existing;
  @override
  State<PlanEditor> createState() => _PlanEditorState();
}

class _PlanEditorState extends State<PlanEditor> {
  static const _receiptUnavailable =
      'Receipt image unavailable. You can attach it again.';
  final form = GlobalKey<FormState>();
  late final title = TextEditingController(text: widget.existing?.title);
  String decimal(int? n) =>
      n == null ? '' : '${n ~/ 100}.${(n % 100).toString().padLeft(2, '0')}';
  late final amount = TextEditingController(
    text: decimal(widget.existing?.amount),
  );
  late final basis = TextEditingController(
    text: decimal(widget.existing?.basis),
  );
  late final note = TextEditingController(text: widget.existing?.note);
  late DateTime date = widget.existing?.date ?? DateTime.now();
  late bool autoPost = widget.existing?.autoPost ?? false;
  late int interval = widget.existing?.interval ?? 0;
  String? account, record;
  late String destinationAccount = widget.existing?.destinationAccount ?? '';
  late bool transfer = widget.existing?.isTransfer ?? false;
  String? _photo;
  Uint8List? _photoBytes;
  DateTime? cycle;

  void _setPhoto(String? encoded) {
    _photo = encoded;
    _photoBytes = null;
    if (encoded == null) return;
    try {
      _photoBytes = base64Decode(encoded);
    } on FormatException {
      // An old attachment should not prevent editing its transaction notes.
    }
  }

  bool processing = false;
  @override
  void initState() {
    super.initState();
    _setPhoto(widget.existing?.attachment);
    record = widget.existing?.recordId;
    cycle = widget.existing?.cycleStart;
    account = widget.existing?.account;
  }

  @override
  void dispose() {
    for (final c in [title, amount, basis, note]) {
      c.dispose();
    }
    super.dispose();
  }

  Future<void> scan() async {
    setState(() => processing = true);
    final recognizer = TextRecognizer();
    try {
      final image = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        maxWidth: 1400,
        imageQuality: 72,
      );
      if (image == null) return;
      final bytes = await image.readAsBytes();
      if (bytes.length > 1500000) {
        throw const FormatException('Image too large');
      }
      final result = await recognizer.processImage(
        InputImage.fromFilePath(image.path),
      );
      if (!mounted) return;
      setState(() {
        _photo = base64Encode(bytes);
        _photoBytes = bytes;
        final existingNote = note.text.trim();
        note.text = existingNote.isEmpty
            ? result.text
            : '$existingNote\n${result.text}';
      });
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Could not read this image. Enter the details manually.',
            ),
          ),
        );
      }
    } finally {
      await recognizer.close();
      if (mounted) setState(() => processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context), type = widget.type;
    final payment = type == PlanType.bill || type == PlanType.template;
    final hasDate = [
      PlanType.bill,
      PlanType.card,
      PlanType.loan,
      PlanType.investment,
      PlanType.warranty,
      PlanType.receipt,
    ].contains(type);
    final hasAmount =
        type != PlanType.rule &&
        type != PlanType.warranty &&
        type != PlanType.shopping;
    final hasBasis = type == PlanType.investment || type == PlanType.loan;
    final selected = account == null || account!.isEmpty
        ? app.activeAccounts.firstOrNull
        : app.activeAccounts.where((a) => a.id == account).firstOrNull;
    return Scaffold(
      appBar: AppBar(title: Text(planLabels[type]!)),
      body: Form(
        key: form,
        child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            TextFormField(
              controller: title,
              decoration: InputDecoration(
                labelText: type == PlanType.rule
                    ? 'When description contains'
                    : 'Name',
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Enter a name' : null,
            ),
            if (type == PlanType.receipt || type == PlanType.warranty)
              DropdownButtonFormField<String>(
                initialValue: app.transactions.any((t) => t.id == record)
                    ? record
                    : '',
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Related transaction',
                ),
                items: [
                  const DropdownMenuItem(value: '', child: Text('None')),
                  for (final t in app.transactions)
                    DropdownMenuItem(
                      value: t.id,
                      child: Text(
                        '${t.title} · ${planAmount(t.amountPaise)}',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(
                  () => record = (v == null || v.isEmpty) ? null : v,
                ),
              ),
            if (type == PlanType.card) ...[
              const SizedBox(height: 14),
              CalendarDateField(
                label: 'Statement cycle starts',
                value: cycle,
                initialDate: date,
                onSelected: (value) => setState(() => cycle = value),
                onClear: () => setState(() => cycle = null),
              ),
              const SizedBox(height: 14),
            ],
            if (hasAmount)
              TextFormField(
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: switch (type) {
                    PlanType.investment => 'Current value (₹)',
                    PlanType.loan => 'Outstanding principal (₹)',
                    PlanType.card => 'Statement balance (₹)',
                    _ => 'Amount (₹)',
                  },
                ),
                validator: (v) => parseRupees(v ?? '') == null
                    ? 'Enter a positive amount'
                    : null,
              ),
            if (hasBasis)
              TextFormField(
                controller: basis,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: InputDecoration(
                  labelText: type == PlanType.investment
                      ? 'Total contributed (₹)'
                      : 'Interest due (₹)',
                ),
                validator: (v) =>
                    v != null &&
                        v.isNotEmpty &&
                        double.tryParse(v) != 0 &&
                        parseRupees(v) == null
                    ? 'Enter a valid amount'
                    : null,
              ),
            if (type == PlanType.investment)
              DropdownButtonFormField<String>(
                initialValue:
                    app.activeAccounts.any(
                      (a) => a.id == account && a.icon == 'invest',
                    )
                    ? account
                    : '',
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Investment account',
                ),
                items: [
                  const DropdownMenuItem(
                    value: '',
                    child: Text('Track separately'),
                  ),
                  for (final a in app.activeAccounts.where(
                    (a) => a.icon == 'invest',
                  ))
                    DropdownMenuItem(
                      value: a.id,
                      child: Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => account = v,
              ),
            if (type == PlanType.bill && !app.together)
              DropdownButtonFormField<bool>(
                isExpanded: true,
                initialValue: transfer,
                decoration: const InputDecoration(labelText: 'Plan type'),
                items: const [
                  DropdownMenuItem(value: false, child: Text('Expense')),
                  DropdownMenuItem(value: true, child: Text('Transfer')),
                ],
                onChanged: (value) => setState(() => transfer = value ?? false),
              ),
            if (payment)
              DropdownButtonFormField<String>(
                isExpanded: true,
                initialValue: selected?.id,
                decoration: InputDecoration(
                  labelText: transfer ? 'From account' : 'Payment account',
                ),
                items: [
                  for (final a in app.activeAccounts)
                    DropdownMenuItem(
                      value: a.id,
                      child: Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => account = v),
                validator: (v) =>
                    selected == null ? 'Choose an active account' : null,
              ),
            if (transfer)
              DropdownButtonFormField<String>(
                key: ValueKey(selected?.id),
                isExpanded: true,
                initialValue:
                    app.activeAccounts.any(
                      (a) => a.id == destinationAccount && a.id != selected?.id,
                    )
                    ? destinationAccount
                    : null,
                decoration: const InputDecoration(labelText: 'To account'),
                items: [
                  for (final a in app.activeAccounts)
                    if (a.id != selected?.id)
                      DropdownMenuItem(
                        value: a.id,
                        child: Text(a.name, overflow: TextOverflow.ellipsis),
                      ),
                ],
                onChanged: (value) => destinationAccount = value ?? '',
                validator: (value) =>
                    value == null ? 'Choose a different active account' : null,
              ),
            if (hasDate) ...[
              const SizedBox(height: 14),
              CalendarDateField(
                label: type == PlanType.warranty
                    ? 'Warranty expires'
                    : type == PlanType.investment
                    ? 'Valuation date'
                    : 'Date',
                value: date,
                onSelected: (value) => setState(() => date = value),
              ),
              const SizedBox(height: 14),
            ],
            if (type == PlanType.bill)
              SwitchListTile(
                title: const Text('Record automatically when due'),
                subtitle: const Text(
                  'Due occurrences enter your ledger when you open the app. No money is moved.',
                ),
                value: autoPost,
                onChanged: (v) => setState(() => autoPost = v),
              ),
            if (type == PlanType.bill)
              DropdownButtonFormField<int>(
                isExpanded: true,
                key: const ValueKey('bill-interval'),
                initialValue: interval,
                items: [
                  for (final e in {
                    0: 'Once',
                    1: 'Monthly',
                    3: 'Quarterly',
                    12: 'Yearly',
                    if (widget.existing case final previous?)
                      if (!const {0, 1, 3, 12}.contains(previous.interval))
                        previous.interval:
                            '${previous.interval} months (existing)',
                  }.entries)
                    DropdownMenuItem(
                      value: e.key,
                      child: Text(
                        e.value,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => interval = v ?? 0),
              ),
            if (type == PlanType.receipt) ...[
              if (_photoBytes case final bytes?)
                Image.memory(
                  bytes,
                  height: 160,
                  errorBuilder: (_, _, _) => const Text(_receiptUnavailable),
                )
              else if (_photo != null)
                const Text(_receiptUnavailable),
              OutlinedButton(
                onPressed: processing ? null : scan,
                child: Text(
                  processing
                      ? 'Reading image…'
                      : 'Attach receipt and read text',
                ),
              ),
            ],
            TextFormField(
              controller: note,
              maxLines: type == PlanType.receipt ? 6 : 2,
              decoration: InputDecoration(
                labelText: type == PlanType.rule || (payment && !transfer)
                    ? 'Category'
                    : type == PlanType.receipt
                    ? 'Review receipt text'
                    : 'Notes',
              ),
              validator: (v) =>
                  type == PlanType.rule && (v ?? '').trim().isEmpty
                  ? 'Enter a category'
                  : null,
            ),
            const SizedBox(height: 20),
            FilledButton(
              onPressed: processing
                  ? null
                  : () {
                      if (!form.currentState!.validate()) return;
                      if (type == PlanType.investment &&
                          account != null &&
                          account!.isNotEmpty &&
                          !app.activeAccounts.any((a) => a.id == account)) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          const SnackBar(
                            content: Text(
                              'Choose an active account or track separately.',
                            ),
                          ),
                        );
                        return;
                      }
                      final old = widget.existing;
                      if (old != null && old.date != date) {
                        cancelReminder(old).catchError((_) {});
                      }
                      app.saveItem(
                        PlannerItem(
                          id:
                              old?.id ??
                              DateTime.now().microsecondsSinceEpoch.toString(),
                          workspace: app.workspace,
                          type: type,
                          title: title.text.trim(),
                          amount: parseRupees(amount.text) ?? 0,
                          basis: parseRupees(basis.text) ?? 0,
                          date: hasDate ? date : null,
                          note: note.text.trim(),
                          interval: interval,
                          autoPost: autoPost,
                          anchorDay: old?.date == date
                              ? old!.anchorDay
                              : date.day,
                          account: type == PlanType.investment
                              ? (account ?? '')
                              : (selected?.id ?? ''),
                          destinationAccount: transfer
                              ? destinationAccount
                              : old?.repaymentCardId ?? '',
                          done: old?.done ?? false,
                          attachment: _photo,
                          recordId: record,
                          cycleStart: cycle,
                        ),
                      );
                      if (type == PlanType.bill && autoPost) {
                        app.recordDueBills(DateTime.now());
                      }
                      Navigator.pop(context);
                    },
              child: const Text('Save'),
            ),
            if (widget.existing != null)
              TextButton(
                onPressed: () async {
                  if (await confirmRemoval(context) && context.mounted) {
                    cancelReminder(widget.existing!).catchError((_) {});
                    app.removeItem(widget.existing!.id);
                    Navigator.pop(context);
                  }
                },
                child: const Text('Delete entry'),
              ),
          ],
        ),
      ),
    );
  }
}

Future<bool> confirmRemoval(BuildContext context) async =>
    await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete this entry?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Delete'),
          ),
        ],
      ),
    ) ??
    false;

class ReportsScreen extends StatelessWidget {
  const ReportsScreen({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    String amount(int paise) => app.showBalance ? planAmount(paise) : '₹ ••••';
    final transactions = app.transactions;
    final shares = expenseShares(transactions);
    final expenseCategory = expenseCategories(transactions);
    final months = {
      for (final t in transactions) DateTime(t.date.year, t.date.month),
    }.toList()..sort((a, b) => b.compareTo(a));
    return SubPage(
      eyebrow: 'Reports',
      title: 'Monthly cash flow',
      children: [
        Builder(
          builder: (_) {
            final now = DateUtils.dateOnly(DateTime.now()),
                end = DateTime(now.year, now.month, now.day + 30);
            var due = 0;
            for (final bill in app.items.where(
              (i) => i.type == PlanType.bill && !i.done && i.date != null,
            )) {
              var d = bill.date!;
              final anchor = bill.anchorDay == 0 ? d.day : bill.anchorDay;
              var steps = 0;
              while (!d.isAfter(end) && steps < 120) {
                steps++;
                due += bill.amount;
                if (bill.interval <= 0) break;
                d = nextMonth(d, bill.interval, anchor);
              }
            }
            final cash = app.accounts
                .where((a) => ['bank', 'cash'].contains(a.icon))
                .fold<int>(
                  0,
                  (sum, a) => sum + accountBalance(a, transactions),
                );
            return ListTile(
              title: const Text('Cash after upcoming bills'),
              subtitle: AdaptivePair(
                primary: const Text('Next 30 days, including overdue bills'),
                secondary: MoneyLabel(amount(cash - due)),
              ),
            );
          },
        ),
        if (months.isEmpty)
          const Text('Add an income or expense to see your first report.'),
        for (final month in months)
          Builder(
            builder: (_) {
              final summary = summarize(transactions, month);
              final categories = <String, int>{};
              for (final t in transactions.where(
                (t) =>
                    t.date.year == month.year &&
                    t.date.month == month.month &&
                    t.kind == TransactionKind.expense,
              )) {
                categories.update(
                  expenseCategory[t]!,
                  (v) => v + (shares[t] ?? 0),
                  ifAbsent: () => (shares[t] ?? 0),
                );
              }
              return Card(
                child: ExpansionTile(
                  title: Text(monthYear(month)),
                  subtitle: Align(
                    alignment: Alignment.centerLeft,
                    child: MoneyLabel(
                      'Net ${amount(summary.savedPaise)}',
                      style: K.label,
                    ),
                  ),
                  children: [
                    _ReportValue('Income', amount(summary.incomePaise)),
                    _ReportValue('Expenses', amount(summary.expensePaise)),
                    for (final e in categories.entries)
                      _ReportValue(
                        e.key.isEmpty ? 'Other' : e.key,
                        amount(e.value),
                      ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

class _ReportValue extends StatelessWidget {
  const _ReportValue(this.label, this.value);
  final String label, value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    child: AdaptivePair(
      primary: Text(label, style: K.bodyStrong),
      secondary: MoneyLabel(value),
    ),
  );
}
