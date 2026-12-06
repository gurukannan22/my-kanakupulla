import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../../../domain/money.dart' show parseRupees;
import '../../../domain/planner.dart';
import '../../common/app_scope.dart';
import '../../common/calendar_date_field.dart';
import '../../common/confirm_removal.dart';
import '../../common/device_scope.dart';
import '../planner/plan_presentation.dart';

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
    try {
      final receipt = await DeviceScope.maybeOf(context)?.services
          ?.scanReceipt();
      if (!mounted || receipt == null) return;
      setState(() {
        _photo = base64Encode(receipt.bytes);
        _photoBytes = receipt.bytes;
        final existingNote = note.text.trim();
        note.text = existingNote.isEmpty
            ? receipt.text
            : '$existingNote\n${receipt.text}';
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
      if (mounted) setState(() => processing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final device = DeviceScope.maybeOf(context)?.services;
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
                        device?.cancelReminder(old).catchError((_) {});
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
                    device?.cancelReminder(widget.existing!).catchError((_) {});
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
