import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart' show ForeignAmount, parseRupees;
import '../../common/account_tile_color.dart';
import '../../common/amount_dialog.dart';
import '../../common/book_scope.dart';
import '../../common/confirm_removal.dart';
import '../../common/eyebrow.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../common/record_presentation.dart';
import '../../common/transaction_form_parts.dart';
import '../../theme.dart';

final _debtRepaymentId = RegExp(r'^debt-repay-(.+)-\d+$');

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
  late ForeignAmount? foreignAmount = t.foreignAmount;
  late bool paidByMe = t.split?.paidByMe ?? true;

  /// Editing a detected record confirms it, as before.
  late RecordStatus status = t.status == RecordStatus.needsReview
      ? RecordStatus.verified
      : t.status;
  String? _fromAccountId;
  String? _toAccountId;
  final form = GlobalKey<FormState>();

  @override
  void initState() {
    super.initState();
    if (t.postings.length == 2 && t.balanceAdjustmentPaise == null) {
      if (t.kind == TransactionKind.transfer) {
        _fromAccountId = t.postings
            .where((p) => p.amountPaise < 0)
            .map((p) => p.accountId)
            .firstOrNull;
        _toAccountId = t.postings
            .where((p) => p.amountPaise > 0)
            .map((p) => p.accountId)
            .firstOrNull;
      } else {
        final counter = t.kind == TransactionKind.income ? 'income' : 'expense';
        _fromAccountId = t.postings
            .where((p) => p.accountId != counter)
            .map((p) => p.accountId)
            .firstOrNull;
      }
    }
  }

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

  bool get _canEditAccounts =>
      t.balanceAdjustmentPaise == null &&
      t.refundOf == null &&
      t.postings.length == 2 &&
      !_debtRepaymentId.hasMatch(t.id);

  void _save(AppController app) {
    if (!form.currentState!.validate()) return;
    try {
      final accounts = {
        for (final a in app.ledger.accountsFor(t.workspaceId))
          if (a.isFinancialAccount) a.id: a,
      };
      final parsedAmount = t.postings.length == 2 && t.balanceAdjustmentPaise == null
          ? parseRupees(amount.text)
          : null;
      final paise = parsedAmount ?? t.amountPaise;

      List<Posting>? nextPostings;
      String? nextAccountLabel;
      if (_canEditAccounts && _fromAccountId != null) {
        if (t.kind == TransactionKind.transfer && _toAccountId != null) {
          if (_fromAccountId == _toAccountId) {
            throw StateError('Choose two different accounts for a transfer.');
          }
          nextPostings = [
            Posting(_fromAccountId!, -paise),
            Posting(_toAccountId!, paise),
          ];
          final fromName = accounts[_fromAccountId]?.name ?? t.accountLabel;
          final toName = accounts[_toAccountId]?.name ?? '';
          nextAccountLabel = toName.isEmpty ? fromName : '$fromName → $toName';
        } else if (t.kind == TransactionKind.expense) {
          nextPostings = [
            Posting(_fromAccountId!, -paise),
            Posting('expense', paise),
          ];
          nextAccountLabel = accounts[_fromAccountId]?.name ?? t.accountLabel;
        } else if (t.kind == TransactionKind.income) {
          nextPostings = [
            Posting(_fromAccountId!, paise),
            Posting('income', -paise),
          ];
          nextAccountLabel = accounts[_fromAccountId]?.name ?? t.accountLabel;
        }
      }

      final edited = t.revised(
        title: title.text.trim(),
        category: category.text.trim(),
        accountLabel: nextAccountLabel,
        labels: labels,
        amount: t.postings.length == 2 && t.balanceAdjustmentPaise == null
            ? parsedAmount
            : null,
        date: date,
        status: status,
        postings: nextPostings,
        split: t.split != null && t.refundOf == null
            ? Split(paidByMe: paidByMe, myShareBps: t.split!.myShareBps)
            : null,
        foreignAmount: foreignAmount,
        clearForeignAmount: foreignAmount == null,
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
      HapticFeedback.mediumImpact();
      FocusManager.instance.primaryFocus?.unfocus();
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

  Future<void> _addLabel(AppController app) async {
    final suggestions = <String>{
      for (final r in app.transactions)
        for (final l in r.labels)
          if (l.trim().isNotEmpty) l.trim(),
    }.toList()..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    final label = await showAddLabelDialog(
      context,
      existing: labels,
      suggestions: suggestions,
    );
    if (label == null || !mounted) return;
    if (labels.any((l) => l.toLowerCase() == label.toLowerCase())) return;
    setState(() => labels = [...labels, label]);
  }

  Future<void> _editCurrency() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showCurrencyPickerDialog(
      context,
      initial: foreignAmount,
    );
    if (mounted && result != null) {
      setState(() => foreignAmount = result.amount);
    }
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: DateUtils.dateOnly(date),
      firstDate: date.year < 1900 ? DateTime(date.year) : DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
    );
    if (picked == null || !mounted) return;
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

  Widget _pair(Widget a, Widget b) => LayoutBuilder(
    builder: (context, box) => box.maxWidth < 300
        ? Column(children: [a, const SizedBox(height: 12), b])
        : Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: a),
              const SizedBox(width: 12),
              Expanded(child: b),
            ],
          ),
  );

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final accounts = app.ledger.accountsFor(t.workspaceId);
    final workspaceTx = app.ledger.transactionsFor(t.workspaceId);
    final financial = accounts.where((a) => a.isFinancialAccount).toList();
    final activeFinancial = app.activeAccountsFor(t.workspaceId);
    final accountsById = {for (final a in financial) a.id: a};
    final transfer = t.kind == TransactionKind.transfer;
    final adjustment = t.balanceAdjustmentPaise != null;
    final shared = t.visibility == Visibility.shared;
    final partner = app.link.partnerName ?? 'Partner';
    String? accountBalanceText(LedgerAccount? account) => account == null
        ? null
        : (app.showBalance
              ? money(accountBalance(account, workspaceTx))
              : '₹ ••••');

    final primaryAccount = _fromAccountId != null
        ? accountsById[_fromAccountId]
        : t.postings
              .map((p) => accountsById[p.accountId])
              .nonNulls
              .firstOrNull;
    final secondaryAccount = _toAccountId != null
        ? accountsById[_toAccountId]
        : t.postings
              .where((p) => p.amountPaise > 0)
              .map((p) => accountsById[p.accountId])
              .nonNulls
              .firstOrNull;
    final accountIndex = primaryAccount == null
        ? -1
        : financial.indexWhere((a) => a.id == primaryAccount.id);
    final bar = accountIndex < 0
        ? K.transfer
        : accountTileColor(financial[accountIndex], accountIndex);

    final canEditAccountPickers =
        _canEditAccounts &&
        activeFinancial.isNotEmpty &&
        (!transfer || activeFinancial.length >= 2);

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
    final time = MaterialLocalizations.of(
      context,
    ).formatTimeOfDay(TimeOfDay.fromDateTime(date));

    final livePaise = t.postings.length == 2 && !adjustment
        ? (parseRupees(amount.text) ?? t.amountPaise)
        : t.amountPaise;
    final heroAmountText = switch (t.balanceAdjustmentPaise) {
      final adj? => money(adj, signed: true, showPaise: true),
      null when t.refundOf != null => money(livePaise, signed: true),
      null => switch (t.kind) {
        TransactionKind.income => money(livePaise, signed: true),
        TransactionKind.expense => money(-livePaise),
        TransactionKind.transfer => money(livePaise),
      },
    };
    final effectiveCategory = !transfer && !adjustment
        ? (category.text.trim().isEmpty ? t.category : category.text.trim())
        : t.category;
    final heroHeading = adjustment
        ? 'Balance adjustment'
        : t.refundOf != null
        ? 'Refund'
        : transfer
        ? 'Transfer'
        : (title.text.trim().isNotEmpty
              ? title.text.trim()
              : (effectiveCategory.isNotEmpty
                    ? effectiveCategory
                    : recordHeading(t)));
    final heroRoute = transfer && !adjustment
        ? '${primaryAccount?.name ?? t.accountLabel} → ${secondaryAccount?.name ?? ''}'
        : (primaryAccount?.name ?? t.accountLabel);

    final actions = <(String, IconData, Tone, VoidCallback)>[
      if (t.status == RecordStatus.needsReview)
        (
          'Confirm transaction',
          Icons.check_circle_outline_rounded,
          K.sage,
          () {
            app.revise(t, t.revised(status: RecordStatus.verified));
            Navigator.pop(context);
          },
        ),
      if (refundable)
        (
          'Record refund',
          Icons.replay_rounded,
          K.blue,
          () async {
            final p = await amountDialog(
              context,
              'Refund received',
              maximum: app.refundable(t),
            );
            if (p != null && context.mounted) {
              app.refund(t, p);
              Navigator.pop(context);
            }
          },
        ),
      if (canCloneRecord(t, app))
        (
          'Duplicate transaction',
          Icons.copy_rounded,
          K.lilac,
          () {
            Navigator.of(context).pushReplacement(
              MaterialPageRoute<void>(
                builder: (_) => RecordEditor(t, copy: true),
              ),
            );
          },
        ),
    ];

    final yourSharePaise = split == null
        ? null
        : (t.amountPaise == livePaise
              ? (expenseShares(app.ledger.transactionsFor(t.workspaceId))[t] ??
                        t.spendingPaise)
                    .abs()
              : (livePaise * split.myShareBps + 5000) ~/ 10000);

    return Scaffold(
      backgroundColor: K.canvas,
      appBar: AppBar(
        backgroundColor: transactionHeaderColor(bar),
        foregroundColor: Colors.white,
        iconTheme: const IconThemeData(color: Colors.white),
        surfaceTintColor: Colors.transparent,
        titleTextStyle: const TextStyle(
          color: Colors.white,
          fontSize: 20,
          fontWeight: FontWeight.w500,
        ),
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
        title: Text(widget.copy ? 'Duplicate record' : 'Record detail'),
        actions: [
          if (!widget.copy)
            IconButton(
              tooltip: 'Delete transaction',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => _delete(app),
            ),
          IconButton(
            tooltip: widget.copy ? 'Save copy' : 'Save transaction',
            icon: const Icon(Icons.check_rounded),
            onPressed: () => _save(app),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: Form(
          key: form,
          child: ListView(
            keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
            padding: const EdgeInsets.fromLTRB(K.pad, K.pad, K.pad, 32),
            children: [
              TransactionHeroCard(
                kind: t.kind,
                category: effectiveCategory,
                heading: heroHeading,
                accounts: [
                  ?primaryAccount,
                  if (transfer && !adjustment) ?secondaryAccount,
                ],
                route: heroRoute,
                amountText: heroAmountText,
                amountColor: recordAmountColor(t),
                status: status,
                isAdjustment: adjustment,
                isShared: shared,
                foreignDisplay: !shared && !transfer && !adjustment
                    ? foreignAmount?.display
                    : null,
              ),
              const SizedBox(height: 18),
              const Eyebrow('DETAILS'),
              const SizedBox(height: 8),
              KCard(
                borderColor: K.border,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TransactionKindStrip(selected: t.kind),
                    const SizedBox(height: 14),
                    if (!transfer && !adjustment) ...[
                      TextFormField(
                        controller: category,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Category',
                          hintText: t.kind == TransactionKind.income
                              ? 'Income'
                              : 'Other',
                          suffixIcon: used.isEmpty
                              ? null
                              : PopupMenuButton<String>(
                                  tooltip: 'Choose category',
                                  icon: Icon(
                                    Icons.keyboard_arrow_down_rounded,
                                    color: K.muted,
                                  ),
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
                      const SizedBox(height: 12),
                    ] else if (adjustment) ...[
                      const TransactionPickerRow(
                        label: 'Category',
                        value: 'Not income or spending',
                        enabled: false,
                      ),
                      const SizedBox(height: 12),
                    ],
                    if (transfer && !adjustment) ...[
                      TransactionPickerRow(
                        label: 'From account',
                        value: primaryAccount?.name ?? t.accountLabel,
                        account: primaryAccount,
                        trailingText: accountBalanceText(primaryAccount),
                        enabled: canEditAccountPickers,
                        onTap: !canEditAccountPickers
                            ? null
                            : () async {
                                final id = await showTransactionAccountSheet(
                                  context,
                                  accounts: activeFinancial,
                                  transactions: workspaceTx,
                                  showBalance: app.showBalance,
                                  title: 'From account',
                                  selectedId: _fromAccountId,
                                );
                                if (id != null && mounted) {
                                  setState(() {
                                    _fromAccountId = id;
                                    if (_toAccountId == id) {
                                      _toAccountId = activeFinancial
                                          .firstWhere((a) => a.id != id)
                                          .id;
                                    }
                                  });
                                }
                              },
                      ),
                      const SizedBox(height: 12),
                      TransactionPickerRow(
                        label: 'To account',
                        value: secondaryAccount?.name ?? t.accountLabel,
                        account: secondaryAccount,
                        trailingText: accountBalanceText(secondaryAccount),
                        enabled: canEditAccountPickers,
                        onTap: !canEditAccountPickers
                            ? null
                            : () async {
                                final id = await showTransactionAccountSheet(
                                  context,
                                  accounts: activeFinancial,
                                  transactions: workspaceTx,
                                  showBalance: app.showBalance,
                                  title: 'To account',
                                  selectedId: _toAccountId,
                                  excludeId: _fromAccountId,
                                );
                                if (id != null && mounted) {
                                  setState(() => _toAccountId = id);
                                }
                              },
                      ),
                    ] else
                      TransactionPickerRow(
                        label: 'Account',
                        value: primaryAccount?.name ?? t.accountLabel,
                        account: primaryAccount,
                        trailingText: accountBalanceText(primaryAccount),
                        enabled: canEditAccountPickers,
                        onTap: !canEditAccountPickers
                            ? null
                            : () async {
                                final id = await showTransactionAccountSheet(
                                  context,
                                  accounts: activeFinancial,
                                  transactions: workspaceTx,
                                  showBalance: app.showBalance,
                                  title: 'Account',
                                  selectedId: _fromAccountId,
                                );
                                if (id != null && mounted) {
                                  setState(() => _fromAccountId = id);
                                }
                              },
                      ),
                    const SizedBox(height: 12),
                    _pair(
                      TextFormField(
                        controller: amount,
                        enabled: t.postings.length == 2 && !adjustment,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Amount (₹)',
                        ),
                        onChanged: (_) => setState(() {}),
                        validator: (s) {
                          if (t.postings.length != 2 || adjustment) return null;
                          return parseRupees(s ?? '') == null
                              ? 'Enter a positive amount'
                              : null;
                        },
                      ),
                      !shared && !transfer && !adjustment && t.postings.length == 2
                          ? TransactionPickerRow(
                              label: 'Currency',
                              value: foreignAmount?.display ?? 'INR',
                              onTap: _editCurrency,
                            )
                          : TransactionPickerRow(
                              label: 'Currency',
                              value: foreignAmount?.display ?? 'INR',
                              enabled: false,
                            ),
                    ),
                    const SizedBox(height: 12),
                    _pair(
                      TransactionPickerRow(
                        label: 'Date',
                        value: recordDateLabel(date),
                        leadingIcon: Icons.calendar_today_outlined,
                        onTap: _pickDate,
                      ),
                      TransactionPickerRow(
                        label: 'Time',
                        value: time,
                        leadingIcon: Icons.schedule_rounded,
                        onTap: _pickTime,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 18),
              const Eyebrow('MORE DETAILS'),
              const SizedBox(height: 8),
              KCard(
                borderColor: K.border,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextFormField(
                      controller: title,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Note',
                        hintText: 'Add a note',
                      ),
                      onChanged: (_) => setState(() {}),
                      validator: (s) =>
                          (s ?? '').trim().isEmpty ? 'Enter a note' : null,
                    ),
                    const SizedBox(height: 14),
                    TransactionLabelsField(
                      labels: labels,
                      onRemove: (label) => setState(
                        () => labels = [
                          for (final item in labels)
                            if (item != label) item,
                        ],
                      ),
                      onAdd: () => _addLabel(app),
                    ),
                    const SizedBox(height: 14),
                    TransactionStatusField(
                      value: status,
                      onChanged: (next) => setState(() => status = next),
                    ),
                  ],
                ),
              ),
              if (shared || split != null) ...[
                const SizedBox(height: 18),
                const Eyebrow('TOGETHER'),
                const SizedBox(height: 8),
                TransactionTogetherCard(
                  partnerName: partner,
                  showSplitDetails: split != null,
                  paidByMe: paidByMe,
                  onPaidByChanged: split != null && t.refundOf == null
                      ? (v) => setState(() => paidByMe = v)
                      : null,
                  shareBps: split?.myShareBps ?? 5000,
                  yourSharePaise: yourSharePaise,
                ),
              ],
              if (!widget.copy && actions.isNotEmpty) ...[
                const SizedBox(height: 18),
                const Eyebrow('ACTIONS'),
                const SizedBox(height: 8),
                KCard(
                  padding: EdgeInsets.zero,
                  borderColor: K.border,
                  child: Column(
                    children: [
                      for (final (i, (label, icon, tone, onTap))
                          in actions.indexed) ...[
                        if (i > 0) const Divider(),
                        ListTile(
                          leading: IconSquare(icon, tone: tone, size: 36),
                          title: Text(label, style: K.bodyStrong),
                          trailing: Icon(
                            Icons.chevron_right_rounded,
                            color: K.muted,
                          ),
                          onTap: onTap,
                        ),
                      ],
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: () => _save(app),
                icon: const Icon(Icons.check_rounded),
                label: Text(
                  widget.copy ? 'Save copy' : 'Save changes',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
