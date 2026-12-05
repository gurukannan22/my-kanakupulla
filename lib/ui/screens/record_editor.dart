import 'package:flutter/material.dart' hide Visibility;

import '../../application/app_controller.dart';
import '../app_scope.dart';
import '../../domain/ledger.dart';
import '../components.dart' show RecordLabelChip;
import '../theme.dart';
import 'account_detail.dart' show accountTileColor;
import '../../domain/money.dart' show parseRupees;
import 'planner.dart' show confirmRemoval;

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

class RecordEditor extends StatefulWidget {
  const RecordEditor(this.record, {super.key, this.copy = false});
  final bool copy;
  final LedgerTransaction record;
  @override
  State<RecordEditor> createState() => _RecordEditorState();
}

class _RecordEditorState extends State<RecordEditor> {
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
    final app = AppScope.of(context);
    final accounts = app.ledger.accountsFor(t.workspaceId);
    final financial = accounts.where((a) => a.isFinancialAccount).toList();
    final names = {for (final a in accounts) a.id: a.name};
    final transfer = t.kind == TransactionKind.transfer;
    final adjustment = t.balanceAdjustmentPaise != null;
    final account = t.postings
        .map((p) => financial.indexWhere((a) => a.id == p.accountId))
        .where((i) => i >= 0)
        .firstOrNull;
    final bar = account == null
        ? K.transfer
        : accountTileColor(financial[account], account);
    String nameOf(bool outgoing) =>
        t.postings
            .where((p) => outgoing ? p.amountPaise < 0 : p.amountPaise > 0)
            .map((p) => names[p.accountId])
            .nonNulls
            .firstOrNull ??
        t.accountLabel;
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
                  _LineValue(label: 'From account', value: nameOf(true)),
                  _LineValue(label: 'To account', value: nameOf(false)),
                ] else
                  _LineValue(
                    label: 'Account',
                    value: account == null
                        ? t.accountLabel
                        : financial[account].name,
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

/// Income / Expense / Transfer, showing which kind this record is.
class _KindStrip extends StatelessWidget {
  const _KindStrip({required this.selected});
  final TransactionKind selected;

  @override
  Widget build(BuildContext context) {
    const kinds = [
      (TransactionKind.income, 'Income'),
      (TransactionKind.expense, 'Expense'),
      (TransactionKind.transfer, 'Transfer'),
    ];
    return Semantics(
      label: 'Record type',
      child: Container(
        height: 46,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(23),
          border: Border.all(color: K.border),
        ),
        clipBehavior: Clip.antiAlias,
        child: Row(
          children: [
            for (final (kind, label) in kinds)
              Expanded(
                child: Container(
                  alignment: Alignment.center,
                  color: kind == selected ? K.transfer : Colors.transparent,
                  child: Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: K.bodyStrong.copyWith(
                      color: kind == selected ? Colors.white : K.text,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _Section extends StatelessWidget {
  const _Section({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(K.pad, 4, K.pad, 20),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final child in children)
          Padding(padding: const EdgeInsets.only(top: 14), child: child),
      ],
    ),
  );
}

/// A grey full-width section heading.
class _Band extends StatelessWidget {
  const _Band(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    color: K.canvas,
    padding: const EdgeInsets.symmetric(horizontal: K.pad, vertical: 18),
    child: Text(text, style: K.body.copyWith(color: K.muted)),
  );
}

/// Label above a value, with a drop-down arrow when it can be changed.
class _LineValue extends StatelessWidget {
  const _LineValue({
    required this.label,
    required this.value,
    this.onTap,
    this.enabled = true,
  });
  final String label, value;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: InputDecorator(
      decoration: _line(label).copyWith(
        enabled: enabled,
        suffixIcon: onTap == null
            ? null
            : Icon(Icons.arrow_drop_down, color: K.text),
      ),
      child: Text(
        value,
        style: K.body.copyWith(fontSize: 18, color: enabled ? K.text : K.faint),
      ),
    ),
  );
}

class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: 4, bottom: 10),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: K.divider)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: K.small.copyWith(color: K.muted, fontSize: 15)),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}

class _AddButton extends StatelessWidget {
  const _AddButton(this.label, {required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: K.text,
      side: BorderSide(color: K.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    icon: CircleAvatar(
      radius: 11,
      backgroundColor: K.transfer,
      child: const Icon(Icons.add, size: 16, color: Colors.white),
    ),
    label: Text(label),
  );
}

class _ActionLink extends StatelessWidget {
  const _ActionLink(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: K.pad, vertical: 16),
      child: Text(
        label,
        style: K.bodyStrong.copyWith(color: K.transfer, fontSize: 17),
      ),
    ),
  );
}

class _LabelDialog extends StatefulWidget {
  const _LabelDialog();
  @override
  State<_LabelDialog> createState() => _LabelDialogState();
}

class _LabelDialogState extends State<_LabelDialog> {
  late final _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _done() {
    final label = _controller.text.trim();
    if (label.isNotEmpty) Navigator.pop(context, label);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Add label'),
    content: TextField(
      controller: _controller,
      autofocus: true,
      textCapitalization: TextCapitalization.sentences,
      decoration: const InputDecoration(labelText: 'Label'),
      onSubmitted: (_) => _done(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _done, child: const Text('Add')),
    ],
  );
}

Future<int?> amountDialog(
  BuildContext context,
  String title, {
  int? maximum,
  int? initial,
  String label = 'Amount (₹)',
  bool allowZero = false,
}) {
  if (maximum != null && maximum <= 0 && !allowZero) {
    return Future.value(null);
  }
  String value = initial == null
      ? ''
      : '${initial ~/ 100}.${(initial % 100).toString().padLeft(2, '0')}';
  String error = '';
  return showDialog<int>(
    context: context,
    builder: (dialog) => StatefulBuilder(
      builder: (ctx, set) {
        void submit() {
          final parsed = allowZero && value.trim() == '0'
              ? 0
              : parseRupees(value);
          if (parsed == null || (maximum != null && parsed > maximum)) {
            set(
              () => error = maximum == null
                  ? 'Enter a positive amount'
                  : 'Enter up to ${money(maximum, showPaise: true)}',
            );
            return;
          }
          Navigator.pop(ctx, parsed);
        }

        return AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 18,
            vertical: 20,
          ),
          title: Text(title),
          content: TextFormField(
            initialValue: value,
            autofocus: true,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            onChanged: (s) => value = s,
            onFieldSubmitted: (_) => submit(),
            decoration: InputDecoration(
              labelText: label,
              errorText: error.isEmpty ? null : error,
              errorMaxLines: 3,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(onPressed: submit, child: const Text('Record')),
          ],
        );
      },
    ),
  );
}
