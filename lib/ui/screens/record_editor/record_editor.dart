import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/categories.dart';
import '../../../domain/ledger.dart';
import '../../../domain/planner.dart';
import '../../../domain/quick_fill.dart';
import '../../../domain/money.dart' show ForeignAmount, parseRupees;
import '../../common/category_picker.dart';
import '../../common/account_tile_color.dart';
import '../../common/amount_dialog.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/confirm_removal.dart';
import '../../common/contact_picker.dart';
import '../../common/eyebrow.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../common/record_presentation.dart';
import '../../common/transaction_form_parts.dart';
import '../../common/undo_snack.dart';
import '../../theme.dart';
import '../../common/amount_field.dart';
import '../../common/control_animation.dart';

final _debtRepaymentId = RegExp(r'^debt-repay-(.+)-\d+$');

/// A plain expense that can be added again from a template.
bool canSaveAsTemplate(LedgerTransaction record, AppController app) {
  if (record.kind != TransactionKind.expense ||
      record.workspaceId != app.workspace ||
      record.refundOf != null ||
      record.split != null ||
      record.foreignAmount != null ||
      record.title.trim().isEmpty) {
    return false;
  }
  final paid = record.postings.where((p) => p.amountPaise < 0).toList();
  return paid.length == 1 &&
      app.activeAccounts.any((a) => a.id == paid.single.accountId) &&
      !app.items.any(
        (i) =>
            i.type == PlanType.template &&
            i.title.trim().toLowerCase() == record.title.trim().toLowerCase(),
      );
}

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
    TransactionKind.repayment =>
      record.settlesDebtId == null &&
          record.settlesListPaymentId == null &&
          record.postings.any((posting) => posting.accountId == 'equity') &&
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
  late TransactionKind _kind = t.kind;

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
        final counter = switch (t.kind) {
          TransactionKind.income => 'income',
          TransactionKind.repayment => 'equity',
          _ => 'expense',
        };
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

  static String _defaultCategory(TransactionKind kind) => switch (kind) {
    TransactionKind.income => 'Income',
    TransactionKind.repayment => 'Repayment',
    TransactionKind.transfer => 'Transfer',
    TransactionKind.expense => 'Other',
  };

  /// A plain record of the owner's can become another type. One that a debt,
  /// list, refund or Together share counts on keeps its type.
  bool _canChangeKind(AppController app, Set<String> accounts) =>
      !widget.copy &&
      _canEditAccounts &&
      t.workspaceId == 'me' &&
      t.visibility != Visibility.shared &&
      t.split == null &&
      t.settlesDebtId == null &&
      t.settlesListPaymentId == null &&
      t.linkedListId == null &&
      app.debtRepaidBy(t) == null &&
      app.debtMadeWith(t) == null &&
      (t.kind != TransactionKind.expense ||
          app.refundable(t) == t.amountPaise) &&
      (t.kind == TransactionKind.transfer
          ? t.postings.every((p) => accounts.contains(p.accountId))
          : t.postings.any((p) => accounts.contains(p.accountId)));

  void _changeKind(TransactionKind next) => setState(() {
    final comesIn = {TransactionKind.income, TransactionKind.repayment};
    if (_kind == TransactionKind.transfer) {
      // Money in went to the second account, money out left the first.
      if (comesIn.contains(next)) _fromAccountId = _toAccountId;
      _toAccountId = null;
    } else if (next == TransactionKind.transfer) {
      final account = _fromAccountId;
      final into = comesIn.contains(_kind);
      _fromAccountId = into ? null : account;
      _toAccountId = into ? account : null;
    }
    // A ready-made category from the other side, such as Groceries on income,
    // is dropped. The owner's own categories stay.
    final typed = category.text.trim();
    final group = categoryInfo(typed)?.group;
    final other =
        group != null &&
        (group == CategoryGroup.income) != (next == TransactionKind.income);
    if (other ||
        typed == _defaultCategory(_kind) ||
        typed == 'Debt repayment' ||
        next == TransactionKind.transfer) {
      category.text = _defaultCategory(next);
    }
    _kind = next;
  });

  void _save(AppController app) {
    if (!form.currentState!.validate()) return;
    try {
      final accounts = {
        for (final a in app.ledger.accountsFor(t.workspaceId))
          if (a.isFinancialAccount) a.id: a,
      };
      final parsedAmount =
          t.postings.length == 2 && t.balanceAdjustmentPaise == null
          ? parseRupees(amount.text)
          : null;
      final paise = parsedAmount ?? t.amountPaise;

      List<Posting>? nextPostings;
      String? nextAccountLabel;
      final acctId =
          _fromAccountId ??
          t.postings
              .where(
                (p) =>
                    p.accountId != 'income' &&
                    p.accountId != 'expense' &&
                    p.accountId != 'equity',
              )
              .map((p) => p.accountId)
              .firstOrNull;
      if ((_canEditAccounts || _kind != t.kind) && acctId != null) {
        if (_kind == TransactionKind.transfer &&
            t.kind != TransactionKind.transfer &&
            (_fromAccountId == null || _toAccountId == null)) {
          throw StateError('Choose both accounts for a transfer.');
        }
        if (_kind == TransactionKind.transfer && _toAccountId != null) {
          if (acctId == _toAccountId) {
            throw StateError('Choose two different accounts for a transfer.');
          }
          nextPostings = [
            Posting(acctId, -paise),
            Posting(_toAccountId!, paise),
          ];
          final fromName = accounts[acctId]?.name ?? t.accountLabel;
          final toName = accounts[_toAccountId]?.name ?? '';
          nextAccountLabel = toName.isEmpty ? fromName : '$fromName → $toName';
        } else if (_kind == TransactionKind.expense) {
          nextPostings = [Posting(acctId, -paise), Posting('expense', paise)];
          nextAccountLabel = accounts[acctId]?.name ?? t.accountLabel;
        } else if (_kind == TransactionKind.income) {
          nextPostings = [Posting(acctId, paise), Posting('income', -paise)];
          nextAccountLabel = accounts[acctId]?.name ?? t.accountLabel;
        } else if (_kind == TransactionKind.repayment) {
          nextPostings = [Posting(acctId, paise), Posting('equity', -paise)];
          nextAccountLabel = accounts[acctId]?.name ?? t.accountLabel;
        }
      }

      final edited = t.revised(
        title: title.text.trim(),
        category: category.text.trim().isNotEmpty
            ? category.text.trim()
            : _defaultCategory(_kind),
        accountLabel: nextAccountLabel,
        labels: labels,
        kind: _kind,
        amount: t.postings.length == 2 && t.balanceAdjustmentPaise == null
            ? parsedAmount
            : null,
        date: date,
        status: status,
        postings: nextPostings,
        split: t.split != null && t.refundOf == null
            ? Split(
                paidByMe: paidByMe,
                myShareBps: t.split!.myShareBps,
                mySharePaise: t.split!.mySharePaise,
              )
            : null,
        foreignAmount: _kind == TransactionKind.transfer ? null : foreignAmount,
        clearForeignAmount:
            foreignAmount == null || _kind == TransactionKind.transfer,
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
    final repays = app.debtRepaidBy(t);
    final confirmed = await confirmRemoval(
      context,
      title: 'Delete this record?',
      message: repays != null
          ? 'The debt with ${repays.person} goes back up by ${app.showBalance ? money(t.amountPaise) : 'this amount'}.'
          : app.debtMadeWith(t) != null
          ? 'The debt made with it stays in Debts.'
          : t.settlesListPaymentId != null || t.linkedListId != null
          ? 'What you added in the list stays there.'
          : null,
    );
    if (!confirmed || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      final undo = app.deleteRecord(t);
      if (undo != null) showUndo(messenger, 'Record deleted', undo);
    } on StateError catch (e) {
      _snack(e.message);
      return;
    }
    Navigator.pop(context);
  }

  void _saveTemplate(AppController app) {
    final paid = t.postings.firstWhere((p) => p.amountPaise < 0);
    try {
      app.saveItem(
        PlannerItem(
          id: 'template-${DateTime.now().microsecondsSinceEpoch}',
          workspace: app.workspace,
          type: PlanType.template,
          title: t.title,
          amount: -paid.amountPaise,
          note: t.category,
          account: paid.accountId,
        ),
      );
    } on StateError catch (e) {
      _snack(e.message);
      return;
    }
    _snack('Template saved. Tap + to use it.');
  }

  Future<void> _addLabel(AppController app) async {
    final suggestions = labelSuggestions(
      app.transactions,
      category: category.text,
    );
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
    final transfer = _kind == TransactionKind.transfer;
    final adjustment = t.balanceAdjustmentPaise != null;
    final shared = t.visibility == Visibility.shared;
    final partner = app.link.partnerName ?? 'Partner';
    String? accountBalanceText(LedgerAccount? account) => account == null
        ? null
        : (app.showBalance
              ? money(accountBalance(account, workspaceTx))
              : K.masked);

    final changed = _kind != t.kind;
    final primaryAccount = _fromAccountId != null || changed
        ? accountsById[_fromAccountId]
        : t.postings.map((p) => accountsById[p.accountId]).nonNulls.firstOrNull;
    final secondaryAccount = _toAccountId != null || changed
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

    // Money lent, borrowed or paid back moves one account only.
    final oneSided =
        transfer &&
        !changed &&
        !adjustment &&
        (primaryAccount == null) != (secondaryAccount == null);
    final leaves = primaryAccount != null;
    final canEditAccountPickers =
        _canEditAccounts &&
        activeFinancial.isNotEmpty &&
        (!transfer || oneSided || activeFinancial.length >= 2);
    final canChangeKind = _canChangeKind(app, accountsById.keys.toSet());
    final debtCandidates = !widget.copy && t.status == RecordStatus.needsReview
        ? app.lentDebtCandidatesForTransaction(t)
        : const [];

    final refundable =
        !widget.copy &&
        (t.workspaceId == 'me' || app.linked) &&
        _kind == TransactionKind.expense &&
        t.refundOf == null &&
        app.refundable(t) > 0;
    final split = t.split;
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(date));

    final livePaise = t.postings.length == 2 && !adjustment
        ? (parseRupees(amount.text) ?? t.amountPaise)
        : t.amountPaise;
    final heroAmountText = switch (t.balanceAdjustmentPaise) {
      final adj? => money(adj, signed: true, showPaise: true),
      null when t.refundOf != null => money(livePaise, signed: true),
      null => switch (_kind) {
        TransactionKind.income ||
        TransactionKind.repayment => money(livePaise, signed: true),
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
        : transfer && !oneSided
        ? 'Transfer'
        : (title.text.trim().isNotEmpty
              ? title.text.trim()
              : (effectiveCategory.isNotEmpty
                    ? effectiveCategory
                    : recordHeading(t)));
    final heroRoute = oneSided
        ? (primaryAccount ?? secondaryAccount)!.name
        : transfer && !adjustment
        ? '${primaryAccount?.name ?? (changed ? 'Choose' : t.accountLabel)} → '
              '${secondaryAccount?.name ?? (changed ? 'Choose' : '')}'
        : (primaryAccount?.name ?? t.accountLabel);

    final actions = <(String, IconData, Tone, VoidCallback)>[
      if (t.status == RecordStatus.needsReview)
        (
          'Confirm record',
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
      if (canSaveAsTemplate(t, app))
        (
          'Save as template',
          Icons.bookmark_add_outlined,
          K.sand,
          () => _saveTemplate(app),
        ),
      if (canCloneRecord(t, app))
        (
          'Duplicate record',
          Icons.copy_rounded,
          K.lilac,
          () {
            Navigator.of(context).pushReplacement(
              SnappyPageRoute<void>(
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
              tooltip: 'Delete record',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => _delete(app),
            ),
          IconButton(
            tooltip: widget.copy ? 'Save copy' : 'Save record',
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
                kind: _kind,
                category: effectiveCategory,
                heading: heroHeading,
                accounts: [
                  ?primaryAccount,
                  if (transfer && !adjustment) ?secondaryAccount,
                ],
                route: heroRoute,
                amountText: heroAmountText,
                amountColor: _kind == TransactionKind.repayment
                    ? K.positive
                    : recordAmountColor(t),
                status: status,
                isAdjustment: adjustment,
                isShared: shared,
                foreignDisplay: !shared && !transfer && !adjustment
                    ? foreignAmount?.display
                    : null,
              ),
              if (debtCandidates.isNotEmpty) ...[
                const SizedBox(height: 14),
                KCard(
                  color: K.notice.bg,
                  borderColor: K.notice.fg.withValues(alpha: .25),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        'Is this a repayment for ${debtCandidates.first.person}?',
                        style: K.title,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        debtCandidates.first.isClosed
                            ? 'Matched by name on your debt history. Repayments do not count as income.'
                            : '${money(debtCandidates.first.remainingPaise)} still open · Repayments update your net worth without counting as income.',
                        style: K.small.copyWith(color: K.muted),
                      ),
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          FilledButton(
                            onPressed: () {
                              app.resolveTransactionAsDebtRepayment(
                                t,
                                debtCandidates.first,
                              );
                              Navigator.pop(context);
                            },
                            child: Text(
                              'Mark as repayment (${debtCandidates.first.person})',
                            ),
                          ),
                          OutlinedButton(
                            onPressed: () {
                              app.revise(
                                t,
                                t.revised(status: RecordStatus.verified),
                              );
                              Navigator.pop(context);
                            },
                            child: Text(
                              t.kind == TransactionKind.income
                                  ? 'Keep as Income'
                                  : 'Keep as Transfer',
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 18),
              const Eyebrow('DETAILS'),
              const SizedBox(height: 8),
              KCard(
                borderColor: K.border,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TransactionKindStrip(
                      selected: _kind,
                      allowTransfer: transfer || activeFinancial.length >= 2,
                      allowRepayment:
                          canChangeKind &&
                          t.kind != TransactionKind.expense &&
                          t.kind != TransactionKind.transfer,
                      onChanged: canChangeKind ? _changeKind : null,
                    ),
                    const SizedBox(height: 14),
                    if (!transfer && !adjustment) ...[
                      TextFormField(
                        controller: category,
                        textCapitalization: TextCapitalization.sentences,
                        onChanged: (_) => setState(() {}),
                        decoration: InputDecoration(
                          labelText: 'Category',
                          hintText: _kind == TransactionKind.repayment
                              ? 'Repayment'
                              : _kind == TransactionKind.income
                              ? 'Income'
                              : 'Other',
                          suffixIcon: CategoryPickButton(
                            controller: category,
                            kind: _kind,
                            history: app.transactions,
                            onPicked: () => setState(() {}),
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
                    if (oneSided)
                      TransactionPickerRow(
                        label: leaves ? 'Paid from' : 'Received in',
                        value: (primaryAccount ?? secondaryAccount)!.name,
                        account: primaryAccount ?? secondaryAccount,
                        trailingText: accountBalanceText(
                          primaryAccount ?? secondaryAccount,
                        ),
                        enabled: canEditAccountPickers,
                        onTap: !canEditAccountPickers
                            ? null
                            : () async {
                                final id = await showTransactionAccountSheet(
                                  context,
                                  accounts: activeFinancial,
                                  transactions: workspaceTx,
                                  showBalance: app.showBalance,
                                  title: leaves ? 'Paid from' : 'Received in',
                                  selectedId: leaves
                                      ? _fromAccountId
                                      : _toAccountId,
                                );
                                if (id != null && mounted) {
                                  setState(() {
                                    if (leaves) {
                                      _fromAccountId = id;
                                    } else {
                                      _toAccountId = id;
                                    }
                                  });
                                }
                              },
                      )
                    else if (transfer && !adjustment) ...[
                      TransactionPickerRow(
                        label: 'From account',
                        value:
                            primaryAccount?.name ??
                            (changed ? 'Choose' : t.accountLabel),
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
                        value:
                            secondaryAccount?.name ??
                            (changed ? 'Choose' : t.accountLabel),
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
                        value:
                            primaryAccount?.name ??
                            (changed ? 'Choose' : t.accountLabel),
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
                      AmountField(
                        controller: amount,
                        enabled: t.postings.length == 2 && !adjustment,
                        labelText: 'Amount',
                        onChanged: (_) => setState(() {}),
                        validator: (s) {
                          if (t.postings.length != 2 || adjustment) return null;
                          return parseRupees(s ?? '') == null
                              ? 'Enter a positive amount'
                              : null;
                        },
                      ),
                      !shared &&
                              !transfer &&
                              !adjustment &&
                              t.postings.length == 2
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
                      decoration: InputDecoration(
                        labelText: 'Note',
                        hintText: 'Add a note',
                        suffixIcon: transfer || adjustment
                            ? null
                            : ContactPickerIconButton(
                                onPressed: () async {
                                  final picked = await pickContactName(
                                    context,
                                    ref.read(deviceServicesProvider),
                                  );
                                  if (picked != null && mounted) {
                                    setState(() => title.text = picked);
                                  }
                                },
                              ),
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
                      suggestions: labelSuggestions(
                        app.transactions,
                        category: category.text,
                        chosen: labels,
                        limit: 3,
                      ),
                      onSuggestion: (label) =>
                          setState(() => labels = [...labels, label]),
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
