import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart' show parseRupees;
import '../../common/account_identity.dart';
import '../../common/account_tile_color.dart';
import '../../common/amount_dialog.dart';
import '../../common/book_scope.dart';
import '../../common/confirm_removal.dart';
import '../../common/record_label_chip.dart';
import '../../theme.dart';

part 'action_link.dart';
part 'add_button.dart';
part 'band.dart';
part 'kind_strip.dart';
part 'label_dialog.dart';
part 'labelled.dart';
part 'line_value.dart';
part 'section.dart';

bool canCloneRecord(LedgerTransaction record, AppController app) {
  if (record.workspaceId != 'me' ||
      record.visibility != Visibility.private ||
      record.status != RecordStatus.verified ||
      record.refundOf != null ||
      record.balanceAdjustmentPaise != null ||
      record.postings.length != 2) {
    return false;
  }
  final accounts = app.activeAccountsFor('me').map((a) => a.id).toSet();
  return switch (record.kind) {
    TransactionKind.transfer => record.postings.every(
      (posting) => accounts.contains(posting.accountId),
    ),
    TransactionKind.expense =>
      record.postings.any((posting) => posting.accountId == 'expense') &&
          record.postings.any(
            (posting) => accounts.contains(posting.accountId),
          ),
    TransactionKind.income =>
      record.postings.any((posting) => posting.accountId == 'income') &&
          record.postings.any(
            (posting) => accounts.contains(posting.accountId),
          ),
  };
}

class RecordEditor extends ConsumerStatefulWidget {
  const RecordEditor(this.record, {super.key, this.copy = false});
  final bool copy;
  final LedgerTransaction record;
  @override
  ConsumerState<RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends ConsumerState<RecordEditor> {
  late final t = widget.record;
  late final title = TextEditingController(text: t.title);
  late final category = TextEditingController(text: t.category);
  late final amount = TextEditingController(
    text:
        '${t.amountPaise ~/ 100}.${(t.amountPaise % 100).toString().padLeft(2, '0')}',
  );
  late DateTime date = (widget.copy ? DateTime.now() : t.date).toLocal();
  late List<String> labels = [...t.labels];

  /// Editing a detected record confirms it, as before.
  late RecordStatus status = t.status == RecordStatus.needsReview
      ? RecordStatus.verified
      : t.status;
  final form = GlobalKey<FormState>();

  @override
  void dispose() {
    title.dispose();
    category.dispose();
    amount.dispose();
    super.dispose();
  }

  void _snack(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  void _save(AppController app) {
    if (!form.currentState!.validate()) return;
    try {
      final edited = t.revised(
        title: title.text.trim(),
        category: category.text.trim(),
        labels: labels,
        amount: t.postings.length == 2 ? parseRupees(amount.text) : null,
        date: date,
        status: status,
      );
      if (widget.copy) {
        if (!canCloneRecord(t, app)) {
          throw StateError('The original accounts must be active.');
        }
        app.addTransaction(
          LedgerTransaction(
            id: 'u${DateTime.now().microsecondsSinceEpoch}',
            workspaceId: edited.workspaceId,
            title: edited.title,
            date: edited.date,
            kind: edited.kind,
            postings: edited.postings,
            category: edited.category,
            accountLabel: edited.accountLabel,
            status: edited.status,
            labels: edited.labels,
            foreignAmount: edited.foreignAmount,
          ),
        );
      } else {
        app.revise(t, edited);
      }
    } on StateError catch (e) {
      _snack(e.message);
      return;
    }
    Navigator.pop(context);
  }

  Future<void> _delete(AppController app) async {
    if (!await confirmRemoval(context) || !mounted) return;
    try {
      app.revise(t, null);
    } on StateError catch (e) {
      _snack(e.message);
      return;
    }
    Navigator.pop(context);
  }

  Future<void> _addLabel() async {
    final label = await showDialog<String>(
      context: context,
      builder: (_) => const _LabelDialog(),
    );
    if (label == null || !mounted) return;
    if (labels.any((l) => l.toLowerCase() == label.toLowerCase())) return;
    setState(() => labels = [...labels, label]);
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(date),
    );
    if (picked == null || !mounted) return;
    setState(
      () => date = DateTime(
        date.year,
        date.month,
        date.day,
        picked.hour,
        picked.minute,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final accounts = app.ledger.accountsFor(t.workspaceId);
    final financial = accounts.where((a) => a.isFinancialAccount).toList();
    final accountsById = {for (final a in financial) a.id: a};
    final transfer = t.kind == TransactionKind.transfer;
    final adjustment = t.balanceAdjustmentPaise != null;
    final account = t.postings
        .map((p) => financial.indexWhere((a) => a.id == p.accountId))
        .where((i) => i >= 0)
        .firstOrNull;
    final bar = account == null
        ? K.transfer
        : accountTileColor(financial[account], account);
    LedgerAccount? accountOnSide(bool outgoing) => t.postings
        .where((p) => outgoing ? p.amountPaise < 0 : p.amountPaise > 0)
        .map((p) => accountsById[p.accountId])
        .nonNulls
        .firstOrNull;
    final used = {
      for (final r in app.transactions)
        if (r.kind == t.kind && r.category.trim().isNotEmpty) r.category.trim(),
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final refundable =
        !widget.copy &&
        (t.workspaceId == 'me' || app.linked) &&
        t.kind == TransactionKind.expense &&
        t.refundOf == null &&
        app.refundable(t) > 0;
    final split = t.split;
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(date));

    Widget pair(Widget a, Widget b) => LayoutBuilder(
      builder: (context, box) => box.maxWidth < 300
          ? Column(children: [a, b])
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: a),
                const SizedBox(width: 28),
                Expanded(child: b),
              ],
            ),
    );

    return Scaffold(
      backgroundColor: K.surface,
      appBar: AppBar(
        backgroundColor: bar,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(widget.copy ? 'Duplicate record' : 'Record detail'),
        actions: [
          if (!widget.copy)
            IconButton(
              tooltip: 'Delete transaction',
              icon: const Icon(Icons.delete),
              onPressed: () => _delete(app),
            ),
          IconButton(
            tooltip: widget.copy ? 'Save copy' : 'Save transaction',
            icon: const Icon(Icons.check),
            onPressed: () => _save(app),
          ),
        ],
      ),
      body: Form(
        key: form,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.only(bottom: 32),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(K.pad, 16, K.pad, 4),
              child: _KindStrip(selected: t.kind),
            ),
            _Section(
              children: [
                if (!transfer && !adjustment)
                  TextFormField(
                    controller: category,
                    textCapitalization: TextCapitalization.sentences,
                    decoration: _line('Category').copyWith(
                      suffixIcon: used.isEmpty
                          ? null
                          : PopupMenuButton<String>(
                              tooltip: 'Choose category',
                              icon: Icon(Icons.arrow_drop_down, color: K.text),
                              color: K.surface,
                              onSelected: (v) =>
                                  setState(() => category.text = v),
                              itemBuilder: (_) => [
                                for (final c in used)
                                  PopupMenuItem(value: c, child: Text(c)),
                              ],
                            ),
                    ),
                  ),
                if (adjustment)
                  const _LineValue(
                    label: 'Category',
                    value: 'Not income or spending',
                    enabled: false,
                  ),
                if (transfer && !adjustment) ...[
                  for (final outgoing in [true, false])
                    _LineValue(
                      label: outgoing ? 'From account' : 'To account',
                      value: accountOnSide(outgoing)?.name ?? t.accountLabel,
                      account: accountOnSide(outgoing),
                    ),
                ] else
                  _LineValue(
                    label: 'Account',
                    value: account == null
                        ? t.accountLabel
                        : financial[account].name,
                    account: account == null ? null : financial[account],
                  ),
                pair(
                  TextFormField(
                    controller: amount,
                    enabled: t.postings.length == 2 && !adjustment,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: _line('Amount (₹)'),
                    validator: (s) {
                      if (t.postings.length != 2 || adjustment) return null;
                      return parseRupees(s ?? '') == null
                          ? 'Enter a positive amount'
                          : null;
                    },
                  ),
                  _LineValue(
                    label: 'Currency',
                    value: t.foreignAmount?.display ?? 'INR',
                    enabled: false,
                  ),
                ),
                pair(
                  _LineValue(
                    label: 'Date',
                    value: '${date.day} ${monthShort(date.month)} ${date.year}',
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: DateUtils.dateOnly(date),
                        firstDate: date.year < 1900
                            ? DateTime(date.year)
                            : DateTime(1900),
                        lastDate: DateTime(2200, 12, 31),
                      );
                      if (picked != null && mounted) {
                        setState(
                          () => date = DateTime(
                            picked.year,
                            picked.month,
                            picked.day,
                            date.hour,
                            date.minute,
                          ),
                        );
                      }
                    },
                  ),
                  _LineValue(label: 'Time', value: time, onTap: _pickTime),
                ),
              ],
            ),
            const _Band('More details'),
            _Section(
              children: [
                TextFormField(
                  controller: title,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: _line('Note'),
                  validator: (s) =>
                      (s ?? '').trim().isEmpty ? 'Enter a note' : null,
                ),
                _Labelled(
                  label: 'Labels',
                  child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final label in labels)
                        RecordLabelChip(
                          label,
                          onDeleted: () => setState(
                            () => labels = [
                              for (final l in labels)
                                if (l != label) l,
                            ],
                          ),
                        ),
                      _AddButton('Add label', onPressed: _addLabel),
                    ],
                  ),
                ),
                _Labelled(
                  label: 'Status',
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<RecordStatus>(
                      value: status,
                      isExpanded: true,
                      dropdownColor: K.surface,
                      style: K.body.copyWith(color: K.text, fontSize: 18),
                      items: const [
                        DropdownMenuItem(
                          value: RecordStatus.verified,
                          child: Text('Cleared'),
                        ),
                        DropdownMenuItem(
                          value: RecordStatus.provisional,
                          child: Text('Uncleared'),
                        ),
                        DropdownMenuItem(
                          value: RecordStatus.needsReview,
                          child: Text('Needs review'),
                        ),
                      ],
                      onChanged: (v) => setState(() => status = v ?? status),
                    ),
                  ),
                ),
                if (t.visibility == Visibility.shared)
                  const _LineValue(
                    label: 'Workspace',
                    value: 'Together',
                    enabled: false,
                  ),
                if (split != null) ...[
                  _LineValue(
                    label: 'Paid by',
                    value: split.paidByMe ? 'You' : 'Partner',
                    enabled: false,
                  ),
                  _LineValue(
                    label: 'Your share',
                    value: money(
                      (expenseShares(
                                app.ledger.transactionsFor(t.workspaceId),
                              )[t] ??
                              t.spendingPaise)
                          .abs(),
                    ),
                    enabled: false,
                  ),
                ],
              ],
            ),
            if (!widget.copy &&
                (refundable ||
                    t.status == RecordStatus.needsReview ||
                    canCloneRecord(t, app))) ...[
              const _Band('Actions'),
              if (t.status == RecordStatus.needsReview)
                _ActionLink('Confirm transaction', () {
                  app.revise(t, t.revised(status: RecordStatus.verified));
                  Navigator.pop(context);
                }),
              if (refundable)
                _ActionLink('Record refund', () async {
                  final p = await amountDialog(
                    context,
                    'Refund received',
                    maximum: app.refundable(t),
                  );
                  if (p != null && context.mounted) {
                    app.refund(t, p);
                    Navigator.pop(context);
                  }
                }),
              if (canCloneRecord(t, app))
                _ActionLink('Duplicate transaction', () {
                  Navigator.of(context).pushReplacement(
                    MaterialPageRoute<void>(
                      builder: (_) => RecordEditor(t, copy: true),
                    ),
                  );
                }),
            ],
          ],
        ),
      ),
    );
  }
}

InputDecoration _line(String label) => InputDecoration(
  labelText: label,
  filled: false,
  floatingLabelBehavior: FloatingLabelBehavior.always,
  labelStyle: K.small.copyWith(color: K.muted, fontSize: 15),
  contentPadding: const EdgeInsets.only(top: 14, bottom: 10),
  border: UnderlineInputBorder(borderSide: BorderSide(color: K.divider)),
  enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: K.divider)),
  disabledBorder: UnderlineInputBorder(
    borderSide: BorderSide(color: K.divider),
  ),
);
