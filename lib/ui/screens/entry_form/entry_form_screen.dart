import 'dart:math' as math;

import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/record_presentation.dart' show recordHeading;
import '../../common/page_tint.dart';
import '../../common/sub_page.dart';
import '../../common/amount_dialog.dart';
import '../../common/chosen_account.dart';
import '../../common/confirm_removal.dart';
import '../../common/edit_row.dart';
import '../../common/form_page.dart';
import '../../common/header_block.dart';
import '../../common/k_card.dart';
import '../../common/segment_gap.dart';
import '../../common/undo_snack.dart';
import '../../common/section_title.dart';
import '../../common/category_circle.dart';
import '../../../application/app_controller.dart';
import '../../../domain/categories.dart';
import '../../../domain/amount_calculator.dart';
import '../../../domain/debt.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart';
import '../../../domain/payment_capture.dart' show unknownPayee;
import '../../../domain/planner.dart';
import '../../../domain/quick_fill.dart';
import '../../../domain/record_form.dart';
import '../../../domain/spent_for.dart';
import '../../common/account_identity.dart';
import '../../common/account_tile_color.dart';
import '../../common/book_scope.dart';
import '../../common/category_picker.dart';
import '../../common/control_animation.dart';
import '../../common/ledger_icons.dart';
import '../../common/name_suggestions.dart';
import '../../common/sheet_select_field.dart';
import '../../common/soft_button.dart';
import '../../common/spent_for_picker.dart';
import '../../common/transaction_form_parts.dart';
import '../../theme.dart';
import '../add_account/add_account_screen.dart';
import '../debts/repay_debt_dialog.dart';
import '../record_editor/transaction_details.dart';
import 'calculator_keys.dart';
import 'choice_card.dart';
import 'record_header.dart';
import 'record_reuse.dart';
import 'transaction_template_picker.dart';
import '../../common/press_scale.dart';
import '../../common/thumb_bar.dart';

final _debtRepaymentId = RegExp(r'^debt-(?:repay|interest)-(.+)-\d+$');

enum EntryKind { expense, income, transfer, repayment, shared }

Future<void> openTransactionComposer(
  BuildContext context, {
  bool transfer = false,
  PlannerItem? template,
}) => openEntryForm(
  context,
  transfer ? EntryKind.transfer : EntryKind.expense,
  template: template,
);

Future<void> openEntryForm(
  BuildContext context,
  EntryKind entry, {
  PlannerItem? template,
  String? captureId,
  String? accountId,
  String? toAccountId,
  int? amountPaise,
  String? category,
  VoidCallback? Function(LedgerTransaction)? afterSave,
}) {
  // A confirmation from the previous screen must not cover the keypad.
  ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
  return Navigator.of(context).push<void>(
    SnappyPageRoute<void>(
      fullscreenDialog: true,
      reducedMotion: MediaQuery.disableAnimationsOf(context),
      builder: (_) => EntryFormScreen(
        entry: entry,
        template: template,
        captureId: captureId,
        accountId: accountId,
        toAccountId: toAccountId,
        amountPaise: amountPaise,
        category: category,
        afterSave: afterSave,
      ),
    ),
  );
}

/// Opens a new record that starts as a copy of [record].
Future<void> openRecordCopy(BuildContext context, LedgerTransaction record) =>
    Navigator.of(context).push<void>(
      SnappyPageRoute(
        builder: (_) => EntryFormScreen.saved(record, copy: true),
      ),
    );

/// The one screen for a record, new or saved. It has two pages that share
/// their fields and checks: the amount with its keypad, and every detail. A new
/// record starts at the amount, a saved one at its details.
class EntryFormScreen extends ConsumerStatefulWidget implements TintedPage {
  const EntryFormScreen({
    super.key,
    required this.entry,
    this.template,
    this.captureId,
    this.accountId,
    this.toAccountId,
    this.amountPaise,
    this.category,
    this.afterSave,
  }) : record = null,
       copy = false;

  /// Opens [record] to view and change it, or with [copy] to add it again.
  const EntryFormScreen.saved(
    LedgerTransaction this.record, {
    super.key,
    this.copy = false,
  }) : entry = EntryKind.expense,
       template = null,
       captureId = null,
       accountId = null,
       toAccountId = null,
       amountPaise = null,
       category = null,
       afterSave = null;

  /// The category the form starts with.
  final String? category;
  final VoidCallback? Function(LedgerTransaction)? afterSave;

  final LedgerTransaction? record;
  final bool copy;
  final PlannerItem? template;

  /// The accounts the form starts with.
  final String? accountId, toAccountId;

  /// The amount a new record starts with.
  final int? amountPaise;

  /// Quick log mode: a detected payment prefills the form and saving
  /// records it against the capture in the private book.
  final String? captureId;
  final EntryKind entry;

  @override
  Color pageTint(BuildContext context) => switch (record) {
    final record? => recordTint(context, record),
    null => PageTint.read(context) ?? PageTint.slate,
  };

  @override
  ConsumerState<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends ConsumerState<EntryFormScreen> {
  /// Inside the page's colour, so sheets and dialogs open in it too.
  late BuildContext _page;

  /// The note. The record's title comes from it, see [_effectiveTitle].
  final _title = TextEditingController();
  final _payee = TextEditingController();
  final _calculator = AmountCalculator();

  /// The record this opened with. [_saved] is null while it is being copied.
  late final _record = widget.record;
  late final _saved = widget.copy ? null : _record;

  /// Which page shows. Leaving the page it opened with can be undone by Back.
  late final bool _startsWithDetails = _record != null;
  late bool _details = _startsWithDetails;

  /// A saved amount is only replaced once a key was pressed.
  bool _amountTouched = false;
  ForeignAmount? _foreignAmount;
  late EntryKind _entry = widget.entry;
  List<String> _labels = [];
  RecordStatus _status = RecordStatus.verified;
  bool _paidByMe = true;
  late String? _from = widget.accountId;
  late String? _to = widget.toAccountId;
  String _category = '';
  bool _categoryChosen = false;
  String? _spentFor;
  bool _spentForTouched = false;
  bool _offRecords = false;
  DateTime _date = DateTime.now();
  CaptureDraft? _capture;
  bool _always = false;
  String? _repaymentTarget;
  final _noteFocus = FocusNode(), _payeeFocus = FocusNode();

  /// Hidden in quick log, where the amount is already known.
  late bool _keypad = widget.captureId == null;

  /// Counted in rupees and paise with one other side, so it can change.
  bool get _canEditAmount => switch (_saved) {
    final t? =>
      t.postings.length == 2 &&
          t.balanceAdjustmentPaise == null &&
          t.refundOf == null,
    null => true,
  };

  bool get _canEditAccounts =>
      _canEditAmount && !_debtRepaymentId.hasMatch(_saved?.id ?? '');

  bool get _kindChanged => _record != null && _transactionKind != _record.kind;

  int? get _paise => switch (_record) {
    final t? when !_canEditAmount || !_amountTouched => t.amountPaise,
    _ => _calculator.amountPaise,
  };

  /// The book the record is in.
  String _space(AppController app) =>
      _record?.workspaceId ?? (_isShared(app) ? 'together' : 'me');

  bool _isShared(AppController app) => _record != null
      ? _record.visibility == Visibility.shared
      : _capture == null &&
            _entry != EntryKind.repayment &&
            (_entry == EntryKind.shared ||
                (app.together && _entry != EntryKind.transfer));

  /// Whether money can come from or go to somewhere outside the accounts. A
  /// detected payment always used one of them.
  bool _canUseOutside(AppController app) =>
      _space(app) == 'me' &&
      !_isShared(app) &&
      _capture == null &&
      _transactionKind != TransactionKind.repayment;

  /// A loan payment from Outside can be kept off Records. Any other record
  /// would leave an account's balance unexplained there.
  bool _canLeaveOut(AppController app) {
    if (_transactionKind != TransactionKind.transfer || !_canUseOutside(app)) {
      return false;
    }
    final chosen = _chosen(app);
    return chosen.from == outsideAccountId &&
        _accountById(app, chosen.to)?.loanType != null;
  }

  String? _accountName(AppController app, String? id) =>
      id == outsideAccountId ? 'Outside' : _accountById(app, id)?.name;

  /// The accounts that can be chosen.
  List<LedgerAccount> _accounts(AppController app) =>
      app.activeAccountsFor(_space(app));

  /// The chosen accounts. A new record starts with the ones used last for its
  /// type, else the first; a saved record never gets one the owner did not
  /// choose.
  ({String? from, String? to}) _chosen(AppController app) {
    if (_record != null) return (from: _from, to: _to);
    final list = _accounts(app);
    final usual = _usual(app, list);
    final outside = _canUseOutside(app);
    final from = _pick(_from ?? usual.from, list, outside: outside);
    return (
      from: from,
      to: _pick(_to ?? usual.to, list, not: from, outside: outside),
    );
  }

  ({String? from, String? to}) _usual(
    AppController app,
    List<LedgerAccount> list,
  ) {
    final records = app.ledger.transactionsFor(_space(app));
    final key = (_transactionKind, records, list.length);
    if (_usualFor != key) {
      _usualFor = key;
      _usualFound = usualAccounts(
        _transactionKind,
        records,
        usable: {for (final a in list) a.id},
        now: DateTime.now(),
      );
    }
    return _usualFound;
  }

  /// Kept while the records are the same, so a rebuild doesn't read them again.
  Object? _usualFor;
  ({String? from, String? to}) _usualFound = (from: null, to: null);

  /// Finds an account by id, also an archived one that the record uses.
  LedgerAccount? _accountById(AppController app, String? id) => app.ledger
      .accountsFor(_space(app))
      .where((a) => a.id == id && a.isFinancialAccount)
      .firstOrNull;

  /// Money lent, borrowed or paid back moves one account only.
  bool _isOneSided(AppController app) =>
      _transactionKind == TransactionKind.transfer &&
      _saved != null &&
      !_kindChanged &&
      !_saved.isOutside &&
      _saved.balanceAdjustmentPaise == null &&
      (_accountById(app, _from) == null) != (_accountById(app, _to) == null);

  /// Picks a valid account id, defaulting to the first of the list.
  String? _pick(
    String? chosen,
    List<LedgerAccount> list, {
    String? not,
    bool outside = false,
  }) {
    if (outside && chosen == outsideAccountId && not != outsideAccountId) {
      return chosen;
    }
    if (list.any((a) => a.id == chosen && a.id != not)) return chosen;
    for (final a in list) {
      if (a.id != not) return a.id;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    final app = ref.read(bookControllerProvider);
    if (_record == null &&
        widget.captureId == null &&
        widget.template == null &&
        !app.together &&
        _entry == EntryKind.expense) {
      _spentFor = spentForMe;
    }
    if (_record case final record?) _applyRecord(record);
    _openedWith = (from: _from, to: _to);
    if (widget.template case final template?) _applyTemplate(template);
    if (widget.category case final category? when category.isNotEmpty) {
      _category = category;
      _categoryChosen = true;
    }
    if (widget.captureId case final id?) {
      final draft = ref.read(bookControllerProvider).captureDraft(id);
      if (draft != null) _applyCapture(draft);
    }
    if (widget.amountPaise case final paise? when paise > 0) {
      _calculator.setAmount(paise);
    }
    _asOpened = _typed;
  }

  /// What closing the form would lose. A new record counts only what was
  /// entered, so looking at another type or account never asks.
  Object get _typed => (
    _record == null ? (_calculator.input, _calculator.pending) : _paise,
    _title.text,
    _payee.text,
    _category,
    _record == null ? (_spentForTouched ? _spentFor : null) : _spentFor,
    _labels.join('\n'),
    _foreignAmount?.display,
    _record == null
        ? null
        : (_entry, _from, _to, _date, _status, _paidByMe, _repaymentTarget),
    _offRecords,
  );
  late Object _asOpened;

  Future<void> _close() async {
    if (_typed == _asOpened) return Navigator.pop(context);
    if (ModalRoute.of(context)?.isCurrent != true) return;
    if (await confirmDiscard(_page) && mounted) Navigator.pop(context);
  }

  void _applyRecord(LedgerTransaction t) {
    _entry = switch (t.kind) {
      TransactionKind.income => EntryKind.income,
      TransactionKind.transfer => EntryKind.transfer,
      TransactionKind.repayment => EntryKind.repayment,
      TransactionKind.expense => EntryKind.expense,
    };
    _title.text = t.note;
    _payee.text = t.payeeName;
    _category = t.category;
    _categoryChosen = t.category.trim().isNotEmpty;
    _spentFor = t.spentFor;
    _offRecords = t.offRecords;
    _calculator.setAmount(t.amountPaise);
    _date = (widget.copy ? DateTime.now() : t.date).toLocal();
    _labels = [...t.labels];
    _foreignAmount = t.foreignAmount;
    _paidByMe = t.split?.paidByMe ?? true;
    // Opening a detected record to edit it confirms it.
    _status = t.status == RecordStatus.needsReview
        ? RecordStatus.verified
        : t.status;
    final ids = t.postings.map((p) => p.accountId);
    if (t.postings.length == 2 && t.balanceAdjustmentPaise == null) {
      if (t.kind == TransactionKind.transfer) {
        _from = t.postings.firstWhere((p) => p.amountPaise < 0).accountId;
        _to = t.postings.firstWhere((p) => p.amountPaise > 0).accountId;
      } else {
        final counter = switch (t.kind) {
          TransactionKind.income => 'income',
          TransactionKind.repayment => 'equity',
          _ => 'expense',
        };
        _from = ids.where((id) => id != counter).firstOrNull;
      }
    } else {
      final app = ref.read(bookControllerProvider);
      bool own(String id) => _accountById(app, id) != null;
      _from = ids.where(own).firstOrNull;
      _to = t.postings
          .where((p) => p.amountPaise > 0)
          .map((p) => p.accountId)
          .where(own)
          .firstOrNull;
    }
  }

  void _applyCapture(CaptureDraft draft) {
    _capture = draft;
    _entry = switch (draft.kind) {
      TransactionKind.income => EntryKind.income,
      TransactionKind.transfer => EntryKind.transfer,
      TransactionKind.repayment => EntryKind.repayment,
      TransactionKind.expense => EntryKind.expense,
    };
    _calculator.setAmount(draft.amountPaise);
    _date = draft.date;
    if (draft.kind != TransactionKind.transfer && draft.payee != unknownPayee) {
      _payee.text = draft.payee;
    }
    _category = draft.category;
    _categoryChosen = draft.categoryPicked;
    _spentFor = null;
    _from = draft.accountId;
    _to = draft.toAccountId;
    _always = draft.always;
    if (draft.kind == TransactionKind.repayment) {
      final app = ref.read(bookControllerProvider);
      final debts = app.lentDebtCandidatesForInflow(
        draft.amountPaise,
        title: draft.payee,
      );
      if (debts.isNotEmpty) {
        _repaymentTarget = 'debt:${debts.first.id}';
      } else {
        final splits = app.openSplitRepaymentCandidates(
          draft.amountPaise,
          title: draft.payee,
        );
        if (splits.isNotEmpty) {
          _repaymentTarget =
              'split:${splits.first.list.id}:${splits.first.fromMember.id}';
        }
      }
    }
  }

  void _applyTemplate(PlannerItem template) {
    _entry = _entry == EntryKind.shared ? EntryKind.shared : EntryKind.expense;
    _title.text = template.title;
    _category = template.note;
    _categoryChosen = template.note.trim().isNotEmpty;
    _spentFor = template.spentFor;
    _from = template.account.isEmpty ? null : template.account;
    _foreignAmount = null;
    _calculator.setAmount(template.amount);
  }

  Future<void> _pickTemplate() async {
    final template = await chooseTransactionTemplate(_page, ref);
    if (mounted && template != null) setState(() => _applyTemplate(template));
  }

  @override
  void dispose() {
    _title.dispose();
    _payee.dispose();
    _noteFocus.dispose();
    _payeeFocus.dispose();
    super.dispose();
  }

  TransactionKind get _transactionKind => switch (_entry) {
    EntryKind.income => TransactionKind.income,
    EntryKind.transfer => TransactionKind.transfer,
    EntryKind.repayment => TransactionKind.repayment,
    _ => TransactionKind.expense,
  };

  String get _heading => switch (_capture) {
    _ when widget.copy => 'Duplicate record',
    _ when _record != null => 'Record detail',
    final c? when c.refundOf != null && _entry == EntryKind.expense =>
      'Refund from ${c.payee}',
    final c? when _entry == EntryKind.repayment => 'Repayment from ${c.payee}',
    final c? when _entry == EntryKind.income => 'Money from ${c.payee}',
    final c? => 'Payment to ${c.payee}',
    null => _newHeading,
  };

  String get _newHeading => switch (_entry) {
    EntryKind.expense => 'New expense',
    EntryKind.income => 'New income',
    EntryKind.transfer => 'New transfer',
    EntryKind.repayment => 'New repayment',
    EntryKind.shared => 'New shared expense',
  };

  bool get _foreignAllowed =>
      _canEditAmount &&
      _transactionKind != TransactionKind.transfer &&
      !_isShared(ref.read(bookControllerProvider));

  String get _effectiveCategory {
    final kind = _transactionKind;
    if (kind == TransactionKind.transfer && (_record == null || _kindChanged)) {
      return 'Transfer';
    }
    final trimmed = _category.trim();
    return trimmed.isEmpty ? defaultCategoryFor(kind) : trimmed;
  }

  /// Transfers name their accounts, and Together has no place for a payee.
  bool get _hasPayee =>
      _transactionKind != TransactionKind.transfer &&
      !_isShared(ref.read(bookControllerProvider));

  /// What is saved as the payee. An older import keeps its payee in the title,
  /// so clearing it there is saved as an empty one.
  String? get _payeeToSave {
    final payee = _payee.text.trim();
    if (!_hasPayee) return _saved?.payee;
    return payee.isEmpty && !(_saved?.id.startsWith('import-') ?? false)
        ? null
        : payee;
  }

  /// What the record is called when the note is left empty.
  String get _effectiveTitle {
    final note = _title.text.trim();
    if (note.isNotEmpty) return note;
    final kind = _transactionKind;
    if (kind != TransactionKind.transfer) {
      final payee = _payee.text.trim();
      if (_hasPayee && payee.isNotEmpty) return payee;
      if (_capture case final capture?) return capture.payee;
      if (_category.trim().isNotEmpty) return _category.trim();
    }
    return _saved?.balanceAdjustmentPaise != null
        ? _saved!.title
        : kindLabel(kind);
  }

  /// A plain record of the owner's can become another type. One that a debt,
  /// list, refund or Together share counts on keeps its type.
  bool _canChangeKind(AppController app) {
    final t = _saved;
    if (t == null) return true;
    bool own(Posting p) =>
        _accountById(app, p.accountId) != null ||
        (t.isOutside && p.accountId == outsideAccountId);
    return _canEditAccounts &&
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
            ? t.postings.every(own)
            : t.postings.any(own));
  }

  /// The types this record can have, in the order of the tabs.
  Map<EntryKind, String> _kinds(AppController app) {
    if (_record != null) {
      if (!_canChangeKind(app)) return {_entry: kindLabel(_transactionKind)};
      return {
        EntryKind.income: 'Income',
        EntryKind.expense: 'Expense',
        if (_entry == EntryKind.transfer || _accounts(app).length > 1)
          EntryKind.transfer: 'Transfer',
        EntryKind.repayment: 'Repayment',
      };
    }
    return {
      EntryKind.income: 'Income',
      if (!app.together || _entry != EntryKind.shared)
        EntryKind.expense: 'Expense',
      if (!app.together) EntryKind.transfer: 'Transfer',
      if (!app.together || _entry == EntryKind.repayment)
        EntryKind.repayment: 'Repayment',
      if (_entry == EntryKind.shared ||
          (app.linked && !app.together && _capture == null))
        EntryKind.shared: 'Shared',
    };
  }

  void _switchKind(EntryKind next) {
    if (_entry == next) return;
    HapticFeedback.selectionClick();
    final app = ref.read(bookControllerProvider);
    final wasShared = _isShared(app);
    final old = _transactionKind;
    setState(() {
      _entry = next;
      final kind = _transactionKind;
      // A ready-made category from the other side, such as Groceries on
      // income, is dropped. The owner's own categories stay.
      final group = categoryInfo(_category)?.group;
      final otherSide =
          group != null &&
          (kind == TransactionKind.repayment ||
              (group == CategoryGroup.income) !=
                  (kind == TransactionKind.income));
      if (!_categoryChosen ||
          otherSide ||
          kind == TransactionKind.transfer ||
          _category.trim() == defaultCategoryFor(old) ||
          _category.trim() == 'Debt repayment') {
        _category = '';
        _categoryChosen = false;
      }
      if (kind == TransactionKind.transfer || _isShared(app)) {
        _foreignAmount = null;
      }
      if (next != EntryKind.repayment) _repaymentTarget = null;
      if (_isShared(app) || kind != TransactionKind.expense) {
        _spentFor = null;
      } else if (_record == null &&
          _capture == null &&
          widget.template == null &&
          _spentFor == null) {
        _spentFor = spentForMe;
      }
      if (_isShared(app) != wasShared) _from = _to = null;
      if (_record != null) _moveAccounts(old, kind);
      if (!_canUseOutside(app)) {
        if (_from == outsideAccountId) _from = null;
        if (_to == outsideAccountId) _to = null;
      }
    });
  }

  /// Keeps the account the money left or reached when the type changes.
  void _moveAccounts(TransactionKind old, TransactionKind next) {
    const comesIn = {TransactionKind.income, TransactionKind.repayment};
    if (old == TransactionKind.transfer) {
      if (comesIn.contains(next)) _from = _to;
      _to = null;
    } else if (next == TransactionKind.transfer && comesIn.contains(old)) {
      _to = _from;
      _from = null;
    }
  }

  void _snack(String message) =>
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(message)));

  /// Works out the amount, or shows the keypad and what is wrong with it.
  bool _finishAmount() {
    if (!_canEditAmount || (_record != null && !_amountTouched)) return true;
    var resolved = false;
    setState(() => resolved = _calculator.finish());
    if (resolved && _calculator.amountPaise != null) return true;
    _toggleDetails(false);
    setState(() {
      _keypad = true;
      if (resolved) _calculator.error = 'Enter an amount greater than zero';
    });
    return false;
  }

  /// Saves the record. With [another] the form stays open for the next one, on
  /// the same date and accounts.
  void _save({bool another = false}) {
    if (!_finishAmount()) return;
    final app = ref.read(bookControllerProvider);
    final paise = _paise!;
    final shared = _isShared(app);
    final kind = _transactionKind;
    final transfer = kind == TransactionKind.transfer;
    final saved = _saved;
    final chosen = _chosen(app);
    // An account that was archived meanwhile is named, not swapped silently.
    final from = _from ?? chosen.from;
    final to = !transfer
        ? null
        : _to == null || (_record == null && _to == from)
        ? chosen.to
        : _to;

    final capture = _capture;
    final refundOf = kind == TransactionKind.expense ? capture?.refundOf : null;
    List<Posting>? postings;
    String? accountLabel;
    if (saved == null || _kindChanged || _accountsChanged) {
      final problem = recordAccountProblem(
        kind: kind,
        from: from,
        to: to,
        usable: {
          for (final a in _accounts(app)) a.id,
          if (saved != null)
            for (final p in saved.postings) p.accountId,
        },
      );
      if (problem != null) return _snack(problem);
      postings = recordPostings(
        kind,
        paise,
        from: from!,
        to: to,
        refund: refundOf != null,
      );
      accountLabel = [
        _accountName(app, from),
        if (transfer) _accountName(app, to),
      ].nonNulls.join(' → ');
    }

    final target =
        kind == TransactionKind.repayment && !shared && _canLinkRepayment(app)
        ? _repaymentTarget
        : null;
    final debtId = target != null && target.startsWith('debt:')
        ? target.substring(5)
        : null;
    if (debtId != null) {
      final debt = app.debts.where((d) => d.id == debtId).firstOrNull;
      if (debt == null || !app.canRepay(debt, paise)) {
        return _snack(
          debt == null || debt.isClosed
              ? 'This debt is closed. Choose another.'
              : 'Only ${money(debt.remainingPaise)} is left on this debt. '
                    'Record the rest separately.',
        );
      }
    }
    final category =
        debtId != null &&
            _effectiveCategory == defaultCategoryFor(TransactionKind.repayment)
        ? 'Debt repayment'
        : _effectiveCategory;
    final foreign = transfer || (shared && saved == null)
        ? null
        : _foreignAmount;

    final offRecords = _offRecords && _canLeaveOut(app);
    final LedgerTransaction record;
    if (saved == null) {
      record = LedgerTransaction(
        id: 'u${DateTime.now().microsecondsSinceEpoch}',
        workspaceId: _space(app),
        refundOf: refundOf,
        title: _effectiveTitle,
        payee: _payeeToSave,
        date: _date,
        kind: kind,
        labels: _labels,
        foreignAmount: foreign,
        category: category,
        accountLabel: accountLabel!,
        status: _status,
        visibility: shared ? Visibility.shared : Visibility.private,
        spentFor: !shared && kind == TransactionKind.expense ? _spentFor : null,
        split: shared && kind == TransactionKind.expense
            ? Split(paidByMe: _paidByMe)
            : null,
        settlesDebtId: debtId,
        offRecords: offRecords,
        postings: postings!,
      );
    } else {
      final split = saved.split;
      record = saved.revised(
        title: _effectiveTitle,
        payee: _payeeToSave,
        clearPayee: _payeeToSave == null,
        category: category,
        accountLabel: accountLabel,
        labels: _labels,
        kind: kind,
        amount: _canEditAmount ? paise : null,
        date: _date,
        status: _status,
        postings: postings,
        split: split != null && saved.refundOf == null
            ? Split(
                paidByMe: _paidByMe,
                myShareBps: split.myShareBps,
                mySharePaise: split.mySharePaise,
              )
            : null,
        foreignAmount: foreign,
        clearForeignAmount: foreign == null,
        spentFor: !shared && kind == TransactionKind.expense ? _spentFor : null,
        clearSpentFor:
            shared || kind != TransactionKind.expense || _spentFor == null,
        settlesDebtId: debtId,
        offRecords: offRecords,
      );
    }

    if (saved != null) {
      try {
        app.revise(saved, record);
      } on StateError catch (e) {
        return _snack(e.message);
      }
    } else if (capture == null) {
      app.addTransaction(record, categoryChosen: _categoryChosen);
    } else if (!app.recordCapture(
      capture.captureId,
      record,
      always: _always,
      categoryChosen: _categoryChosen,
    )) {
      _snack('This payment is already recorded.');
      Navigator.pop(context);
      return;
    }
    if (target != null) _linkRepayment(app, target, record);

    // A payee rule can revise the record as it is added.
    final recorded = saved == null ? _kept(app, record) ?? record : record;
    final undoAfterSave = widget.afterSave?.call(recorded);
    HapticFeedback.mediumImpact();
    FocusManager.instance.primaryFocus?.unfocus();
    if (another) {
      return _startAnother(recorded, from, to, linked: target != null);
    }
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    navigator.pop();
    if (saved == null) {
      showSaved(
        messenger,
        shared ? 'Saved to Together.' : 'Record saved',
        view: () => _viewKept(app, recorded, navigator),
        // A payment that also changed a debt, list or detected payment is
        // taken back on its own page, which says what else changes.
        undo: target == null && capture == null
            ? () {
                if (_takeBack(app, recorded, messenger, navigator)) {
                  undoAfterSave?.call();
                }
              }
            : null,
      );
    }
  }

  /// [record] as it is in the book now, or null once it is deleted.
  static LedgerTransaction? _kept(
    AppController app,
    LedgerTransaction record,
  ) => app.ledger
      .transactionsFor(record.workspaceId)
      .where((t) => t.id == record.id)
      .firstOrNull;

  static void _viewKept(
    AppController app,
    LedgerTransaction record,
    NavigatorState navigator,
  ) {
    final kept = _kept(app, record);
    if (kept != null && navigator.mounted) {
      showTransactionDetails(navigator.context, kept);
    }
  }

  /// Reports the outcome and returns whether the saved line can be cleared.
  static bool _takeBack(
    AppController app,
    LedgerTransaction record,
    ScaffoldMessengerState messenger,
    NavigatorState navigator,
  ) {
    var kept = _kept(app, record);
    var deleted = false;
    if (identical(kept, record)) {
      try {
        app.deleteRecord(record);
      } on StateError {
        // Deletion can be blocked by a linked record, such as a refund.
      }
      kept = _kept(app, record);
      deleted = kept == null;
    }
    final message = deleted
        ? 'Record deleted'
        : kept != null && !identical(kept, record)
        ? "Couldn't undo. The record has changed."
        : "Couldn't undo";
    showWithActions(messenger, message, {
      if (kept != null) 'View': () => _viewKept(app, record, navigator),
    }, error: !deleted);
    return kept == null;
  }

  /// The record saved last while this form stays open.
  LedgerTransaction? _last;
  bool _lastLinked = false;

  void _startAnother(
    LedgerTransaction record,
    String? from,
    String? to, {
    required bool linked,
  }) {
    setState(() {
      _last = record;
      _lastLinked = linked;
      _from = from;
      _to = to;
      _calculator.press('AC');
      _title.clear();
      _payee.clear();
      _category = '';
      _categoryChosen = false;
      _spentFor =
          !_isShared(ref.read(bookControllerProvider)) &&
              _entry == EntryKind.expense
          ? spentForMe
          : null;
      _spentForTouched = false;
      _labels = [];
      _foreignAmount = null;
      _repaymentTarget = null;
      _offRecords = false;
      _status = RecordStatus.verified;
      _details = false;
      _keypad = true;
      _asOpened = _typed;
    });
  }

  /// What was just saved, until the next amount is typed.
  Widget _lastSaved(LedgerTransaction last) {
    final app = ref.read(bookControllerProvider);
    final style = K.headerNote.copyWith(color: K.onTint);
    return Wrap(
      alignment: WrapAlignment.center,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Semantics(
          liveRegion: true,
          child: Text(
            '${last.title} ${money(last.amountPaise)} saved',
            textAlign: TextAlign.center,
            style: style,
          ),
        ),
        if (!_lastLinked)
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: K.onTint,
              minimumSize: const Size(48, 48),
            ),
            onPressed: () {
              final cleared = _takeBack(
                app,
                last,
                ScaffoldMessenger.of(context),
                Navigator.of(context),
              );
              if (cleared) setState(() => _last = null);
            },
            child: const Text('Undo'),
          ),
      ],
    );
  }

  /// The accounts a saved record came with.
  late final ({String? from, String? to}) _openedWith;
  bool get _accountsChanged =>
      _canEditAccounts && (from: _from, to: _to) != _openedWith;

  /// Counts [record] towards the debt or split list it pays back.
  void _linkRepayment(
    AppController app,
    String target,
    LedgerTransaction record,
  ) {
    final parts = target.split(':');
    if (parts.first == 'debt') {
      app.applyDebtRepaymentProgress(
        target.substring(5),
        record.amountPaise,
        date: _date,
      );
    } else if (parts.length == 3) {
      final me = app.membersForList(parts[1]).where((m) => m.isMe).firstOrNull;
      if (me == null) return;
      app.recordSplitPayment(
        listId: parts[1],
        fromMemberId: parts[2],
        toMemberId: me.id,
        amountPaise: record.amountPaise,
        date: _date,
        note: record.title,
        matchTransaction: record,
      );
    }
  }

  /// A saved repayment that already pays something back keeps that link.
  bool _canLinkRepayment(AppController app) {
    final t = _saved;
    return t == null ||
        (t.workspaceId == 'me' &&
            t.visibility == Visibility.private &&
            _canEditAccounts &&
            t.settlesDebtId == null &&
            t.settlesListPaymentId == null &&
            app.debtRepaidBy(t) == null &&
            app.debtMadeWith(t) == null &&
            !app.linkedPersonalTransactionIds.contains(t.id));
  }

  Future<void> _delete(AppController app, LedgerTransaction t) async {
    final repays = app.debtRepaidBy(t);
    final confirmed = await confirmRemoval(
      _page,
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

  void _saveTemplate(AppController app, LedgerTransaction t) {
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
    _snack('Template saved. Find it under Templates in a new record.');
  }

  Future<void> _editCurrency() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final result = await showCurrencyPickerDialog(
      _page,
      initial: _foreignAmount,
    );
    if (mounted && result != null) {
      setState(() => _foreignAmount = result.amount);
    }
  }

  void _toggleDetails(bool show) {
    if (_details == show) return;
    if (show) _calculator.finish();
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _details = show);
  }

  /// The page takes the colour of the account the money leaves or lands in.
  Color _pageColor(AppController app) {
    if (_isShared(app)) return PageTint.together;
    final list = _record == null
        ? _accounts(app)
        : [
            for (final a in app.ledger.accountsFor(_space(app)))
              if (a.isFinancialAccount) a,
          ];
    final chosen = _chosen(app);
    var i = list.indexWhere((a) => a.id == chosen.from);
    if (i < 0) i = list.indexWhere((a) => a.id == chosen.to);
    return i < 0 ? PageTint.slate : accountTileColor(list[i], i);
  }

  Future<void> _chooseCategory(AppController app) async {
    final picked = await pickCategory(
      _page,
      kind: _transactionKind,
      history: app.transactions,
      selected: _category,
      suggested: _categoryFromText(app),
    );
    if (picked != null && mounted) {
      setState(() {
        _category = picked.trim();
        _categoryChosen = true;
      });
    }
  }

  /// A category that fits the note, else one that fits the payee.
  String? _categoryFromText(AppController app) {
    for (final text in [_title.text, if (_hasPayee) _payee.text]) {
      final found = categoryForTitle(
        text,
        _transactionKind,
        app.transactions,
        skip: app.tags.hidesCategory,
      );
      if (found != null) return found;
    }
    return null;
  }

  /// Fills the category from the note or payee until the owner picks one.
  void _suggestCategory() => setState(() {
    if (_categoryChosen ||
        _transactionKind == TransactionKind.transfer ||
        _transactionKind == TransactionKind.repayment) {
      return;
    }
    _category = _categoryFromText(ref.read(bookControllerProvider)) ?? '';
  });

  Future<void> _addLabel(AppController app) async {
    final suggestions = labelSuggestions(
      app.transactions,
      tags: app.tags,
      category: _category,
    );
    final label = await showAddLabelDialog(
      _page,
      existing: _labels,
      suggestions: suggestions,
    );
    if (label == null || !mounted) return;
    if (_labels.any((l) => l.toLowerCase() == label.toLowerCase())) return;
    setState(() => _labels = [..._labels, label]);
  }

  Future<void> _chooseSpentFor(AppController app) async {
    final picked = await pickSpentFor(
      _page,
      app,
      current: _spentFor,
      allowUnset:
          _record != null || _capture != null || widget.template != null,
    );
    if (picked != null && mounted) {
      setState(() {
        _spentFor = picked.value;
        _spentForTouched = true;
      });
    }
  }

  /// Moves the record to today or [daysAgo] days before, at the same time.
  void _useDay(int daysAgo) {
    final now = DateTime.now();
    setState(
      () => _date = DateTime(
        now.year,
        now.month,
        now.day - daysAgo,
        _date.hour,
        _date.minute,
      ),
    );
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: _page,
      initialDate: DateUtils.dateOnly(_date),
      firstDate: _date.year < 1900 ? DateTime(_date.year) : DateTime(1900),
      lastDate: DateTime(2200, 12, 31),
    );
    if (picked == null || !mounted) return;
    setState(
      () => _date = DateTime(
        picked.year,
        picked.month,
        picked.day,
        _date.hour,
        _date.minute,
      ),
    );
  }

  Future<void> _pickTime() async {
    final time = await showTimePicker(
      context: _page,
      initialTime: TimeOfDay.fromDateTime(_date),
    );
    if (time == null || !mounted) return;
    setState(
      () => _date = DateTime(
        _date.year,
        _date.month,
        _date.day,
        time.hour,
        time.minute,
      ),
    );
  }

  Future<void> _chooseAccount(
    AppController app,
    String title, {
    bool destination = false,
  }) async {
    final list = _accounts(app);
    if (list.isEmpty) return openAddAccount(_page);
    final chosen = _chosen(app);
    final pair =
        _transactionKind == TransactionKind.transfer && !_isOneSided(app);
    final id = await showTransactionAccountSheet(
      _page,
      accounts: list,
      transactions: app.ledger.transactionsFor(_space(app)),
      showBalance: app.showBalance,
      title: title,
      selectedId: destination ? chosen.to : chosen.from,
      excludeId: destination && pair ? chosen.from : null,
      outside: _canUseOutside(app) && !_isOneSided(app),
    );
    if (id == null || !mounted) return;
    setState(() {
      if (destination) {
        _to = id;
        return;
      }
      _from = id;
      if (pair && _to == id) _to = _pick(null, list, not: id);
    });
  }

  /// Money others owe the owner that this repayment can settle.
  List<SheetSelectOption<String>> _repaymentTargets(AppController app) => [
    const SheetSelectOption(value: '', label: 'None (standalone)'),
    for (final d in app.debts.where(
      (d) =>
          d.kind == DebtKind.lent &&
          !d.isClosed &&
          // Its repayment is split into two new records.
          (d.interest == null || (_record == null && _capture == null)),
    ))
      SheetSelectOption(
        value: 'debt:${d.id}',
        label:
            'Debt · ${d.person} (${_shown(app, d.owedOn(DateTime.now()))} left)',
        category: 'Debts',
      ),
    for (final list in app.allLists.where(
      (l) => l.isSplit && !l.isArchived && !l.isLocked,
    ))
      if (app.splitSummary(list.id) case final summary?)
        if (app.membersForList(list.id).where((m) => m.isMe).firstOrNull
            case final me?)
          for (final tr in summary.suggestedTransfers.where(
            (tr) => tr.toMemberId == me.id,
          ))
            if (app
                    .membersForList(list.id)
                    .where((m) => m.id == tr.fromMemberId)
                    .firstOrNull
                case final fromM?)
              SheetSelectOption(
                value: 'split:${list.id}:${fromM.id}',
                label:
                    '${list.name} · ${fromM.name} (${_shown(app, tr.amountPaise)})',
                category: 'Split lists',
              ),
  ];

  Widget _tabs(AppController app) {
    final options = _kinds(app);
    return LayoutBuilder(
      builder: (context, box) => SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: ConstrainedBox(
          constraints: BoxConstraints(minWidth: box.maxWidth),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.s2),
            child: Row(
              mainAxisAlignment: options.length > 3
                  ? MainAxisAlignment.spaceBetween
                  : MainAxisAlignment.center,
              children: [
                for (final MapEntry(:key, value: label) in options.entries)
                  Semantics(
                    button: true,
                    selected: key == _entry,
                    child: PressInk(
                      borderRadius: BorderRadius.circular(K.rSm),
                      onTap: () => _switchKind(key),
                      child: Container(
                        constraints: const BoxConstraints(minHeight: 48),
                        padding: const EdgeInsets.symmetric(horizontal: 9),
                        alignment: Alignment.center,
                        child: IntrinsicWidth(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              Text(
                                label,
                                textAlign: TextAlign.center,
                                style: K.bodyStrong.copyWith(
                                  color: key == _entry
                                      ? K.onTint
                                      : K.onTintMuted,
                                ),
                              ),
                              const SizedBox(height: 5),
                              AnimatedContainer(
                                duration:
                                    MediaQuery.disableAnimationsOf(context)
                                    ? Duration.zero
                                    : kSnapDuration,
                                height: 3,
                                decoration: BoxDecoration(
                                  color: key == _entry
                                      ? K.onTint
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(K.rBar),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// The amount. [onTap] asks for it where there is no keypad.
  Widget _amount({VoidCallback? onTap}) {
    final raw = _calculator.input;
    final parts = raw.split('.');
    final amount = raw.isEmpty
        ? '0'
        : '${groupIndianDigits(parts.first.replaceFirst('-', ''))}'
              '${parts.length == 2 ? '.${parts.last}' : ''}';
    final minus = raw.startsWith('-') ? '−' : '';
    final sign = minus.isNotEmpty
        ? minus
        : switch (_entry) {
            EntryKind.expense || EntryKind.shared => '−',
            EntryKind.income || EntryKind.repayment => '+',
            EntryKind.transfer => '',
          };
    final words = amountWordsFor(raw);
    final note = K.headerNote.copyWith(color: K.onTint);
    final figure = Column(
      children: [
        if (_calculator.pending case final pending?)
          Text(pending, style: K.h2.copyWith(color: K.onTint)),
        FittedBox(
          fit: BoxFit.scaleDown,
          child: Text(
            '$minus₹$amount',
            semanticsLabel: '$sign₹$amount',
            style: K.heroAmount.copyWith(fontSize: 58),
          ),
        ),
        if (_calculator.error case final error?)
          Text(
            error,
            textAlign: TextAlign.center,
            style: note.copyWith(fontWeight: FontWeight.w600),
          )
        else if (words != null && raw.isNotEmpty)
          Text(words, textAlign: TextAlign.center, style: note)
        else if (_last case final last? when raw.isEmpty)
          _lastSaved(last),
        if (_foreignAmount case final foreign?)
          Text(
            '${foreign.display} · statement amount in INR',
            textAlign: TextAlign.center,
            style: note,
          ),
        if (onTap != null) Text('Tap to change the amount', style: note),
      ],
    );
    return onTap == null
        ? figure
        : Semantics(
            button: true,
            child: PressInk(
              borderRadius: BorderRadius.circular(K.rSm),
              onTap: onTap,
              child: figure,
            ),
          );
  }

  /// The two or three choices every record needs, in one card.
  Widget _choices(AppController app, bool shared) {
    final chosen = _chosen(app);
    final fromAccount = _accountById(app, chosen.from);
    final toAccount = _accountById(app, chosen.to);
    Widget account(String label, LedgerAccount? account, {bool to = false}) =>
        ChoiceRow(
          leading: (to ? chosen.to : chosen.from) == outsideAccountId
              ? const ChoiceIcon(outsideIcon)
              : account == null
              ? const ChoiceIcon(Icons.account_balance_outlined)
              : AccountBadge(account, size: 40, radius: K.s3),
          label: label,
          value:
              _accountName(app, to ? chosen.to : chosen.from) ??
              (_accounts(app).isEmpty ? 'Add an account' : 'Choose'),
          trailing: account == null ? null : _balanceText(app, account),
          onTap: _canEditAccounts
              ? () => _chooseAccount(app, label, destination: to)
              : null,
        );
    if (_isOneSided(app)) {
      return ChoiceCard([
        account('Account', fromAccount ?? toAccount, to: fromAccount == null),
      ]);
    }
    if (_entry == EntryKind.transfer) {
      return _record == null && _accounts(app).length < 2
          ? ChoiceCard([
              ChoiceRow(
                leading: const ChoiceIcon(Icons.add_rounded),
                label: 'A transfer needs two accounts',
                value: 'Add an account',
                onTap: () => openAddAccount(_page),
              ),
            ])
          : ChoiceCard([
              account('From account', fromAccount),
              account('To account', toAccount, to: true),
            ]);
    }
    final category = ChoiceRow(
      leading: _category.trim().isEmpty
          ? const ChoiceIcon(Icons.category_outlined)
          : CategoryCircle(_category, size: 40),
      label: 'Category',
      value: _category.trim().isEmpty ? 'Choose' : _category,
      onTap: () => _chooseCategory(app),
    );
    if (_entry == EntryKind.repayment && _canLinkRepayment(app)) {
      final targets = _repaymentTargets(app);
      if (targets.length > 1) {
        return ChoiceCard([
          _targetRow(app, targets),
          account('Account', fromAccount),
        ]);
      }
    }
    if (_transactionKind != TransactionKind.expense) {
      return ChoiceCard([category, account('Account', fromAccount)]);
    }
    final paise = _paise;
    return ChoiceCard([
      if (shared && (_record == null || _record.split != null))
        ChoiceRow(
          leading: const ChoiceIcon(Icons.person_outline_rounded),
          label: 'Paid by',
          value: _paidByMe ? 'You' : app.link.partnerName ?? 'Partner',
          trailing: paise == null
              ? 'Split 50 / 50'
              : 'Your share ${money(_share(app, paise))}',
          onTap: () => _choosePaidBy(app),
        ),
      account('Account', fromAccount),
      category,
    ]);
  }

  Widget _recordsSwitch(AppController app, {EdgeInsets? padding}) =>
      SwitchListTile(
        contentPadding: padding,
        title: const Text('Show in Records'),
        subtitle: Text(
          _offRecords
              ? 'Only on the page of ${_accountName(app, _chosen(app).to)}. It '
                    'still lowers what you owe.'
              : 'It lowers what you owe, and no account pays for it.',
        ),
        value: !_offRecords,
        onChanged: (show) => setState(() => _offRecords = !show),
      );

  String _shown(AppController app, int paise) =>
      app.showBalance ? money(paise) : K.masked;

  String _balanceText(AppController app, LedgerAccount account) => _shown(
    app,
    accountBalance(
      account,
      recordsToday(app.ledger.transactionsFor(_space(app))),
    ),
  );

  /// The owner's part of a shared expense of [paise].
  int _share(AppController app, int paise) {
    final t = _saved;
    if (t != null && t.amountPaise == paise) {
      return (expenseShares(app.ledger.transactionsFor(t.workspaceId))[t] ??
              t.spendingPaise)
          .abs();
    }
    return (paise * (t?.split?.myShareBps ?? 5000) + 5000) ~/ 10000;
  }

  /// Asks for the amount in a dialog where the screen has no room for keys.
  Future<void> _typeAmount() async {
    final paise = await amountDialog(
      _page,
      'Amount',
      initial: _paise,
      action: 'Change amount',
    );
    if (paise == null || !mounted) return;
    setState(() {
      _calculator.setAmount(paise);
      _amountTouched = true;
    });
  }

  Widget _targetRow(
    AppController app,
    List<SheetSelectOption<String>> targets,
  ) {
    final chosen = targets
        .where((o) => o.value == _repaymentTarget)
        .firstOrNull;
    final debt = app.debts
        .where((d) => 'debt:${d.id}' == chosen?.value)
        .firstOrNull;
    return ChoiceRow(
      leading: const ChoiceIcon(Icons.handshake_outlined),
      label: 'From debt or split',
      value: debt?.person ?? chosen?.label ?? 'Not linked',
      trailing: debt == null
          ? null
          : '${_shown(app, debt.remainingPaise)} left',
      onTap: () => _chooseTarget(targets, chosen),
    );
  }

  Future<void> _chooseTarget(
    List<SheetSelectOption<String>> targets,
    SheetSelectOption<String>? chosen,
  ) async {
    final picked = await showOptionsSheet<String>(
      _page,
      title: 'Link to debt or split',
      options: targets,
      selected: chosen ?? targets.first,
    );
    if (picked == null || !mounted) return;
    final app = ref.read(bookControllerProvider);
    final debt = app.debts
        .where((d) => 'debt:${d.id}' == picked.value)
        .firstOrNull;
    if (debt?.interest != null) {
      final saved = await repayDebtDialog(
        _page,
        app,
        debt!,
        amountPaise: _paise,
        paidFrom: _chosen(app).from,
        date: _date,
      );
      if (saved && mounted) Navigator.pop(context);
      return;
    }
    setState(
      () => _repaymentTarget = picked.value.isEmpty ? null : picked.value,
    );
  }

  Future<void> _chooseKind(AppController app) async {
    final options = [
      for (final MapEntry(:key, :value) in _kinds(app).entries)
        SheetSelectOption(value: key, label: value),
    ];
    final picked = await showOptionsSheet<EntryKind>(
      _page,
      title: 'Type',
      options: options,
      selected: options.where((o) => o.value == _entry).firstOrNull,
    );
    if (picked != null && mounted) _switchKind(picked.value);
  }

  Future<void> _chooseStatus() async {
    final options = [
      for (final s in const [
        RecordStatus.verified,
        RecordStatus.provisional,
        RecordStatus.needsReview,
      ])
        SheetSelectOption(value: s, label: recordStatusLabel(s)),
    ];
    final picked = await showOptionsSheet<RecordStatus>(
      _page,
      title: 'Status',
      options: options,
      selected: options.where((o) => o.value == _status).firstOrNull,
    );
    if (picked != null && mounted) setState(() => _status = picked.value);
  }

  Future<void> _choosePaidBy(AppController app) async {
    final options = [
      const SheetSelectOption(value: true, label: 'You'),
      SheetSelectOption(value: false, label: app.link.partnerName ?? 'Partner'),
    ];
    final picked = await showOptionsSheet<bool>(
      _page,
      title: 'Paid by',
      options: options,
      selected: options[_paidByMe ? 0 : 1],
    );
    if (picked != null && mounted) setState(() => _paidByMe = picked.value);
  }

  Widget _amountPanel(AppController app, bool shared) => LayoutBuilder(
    builder: (context, box) {
      // Leave room for the tabs and amount when the screen is short (small
      // phone, large text, or a keyboard is open); drop the keypad entirely
      // rather than overflow.
      final room = box.maxHeight - 48 - 150;
      final keypad = room >= 160 ? math.min(296.0, room) : 0.0;
      final now = DateTime.now();
      final today = DateUtils.isSameDay(_date, now);
      final yesterday = DateUtils.isSameDay(
        _date,
        DateTime(now.year, now.month, now.day - 1),
      );
      // Offered beside the date, so the calendar is only for older days.
      final quickDay = _record == null && _capture == null;
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _tabs(app),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(K.pad, K.s2, K.pad, K.s3),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _amount(
                    onTap: !_keypad
                        ? () => setState(() => _keypad = true)
                        : keypad == 0
                        ? _typeAmount
                        : null,
                  ),
                  // The line about the last record has its own space around it.
                  if (_last == null || _calculator.input.isNotEmpty)
                    const SizedBox(height: K.s4),
                  _choices(app, shared),
                  if (_canLeaveOut(app)) ...[
                    const SizedBox(height: K.s2),
                    ChoiceCard([
                      _recordsSwitch(
                        app,
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                      ),
                    ]),
                  ],
                  const SizedBox(height: K.s3),
                  Row(
                    children: [
                      for (final (i, (flex, chip)) in [
                        (
                          8,
                          QuickChip(
                            icon: quickDay && yesterday
                                ? null
                                : Icons.calendar_today_outlined,
                            label: today
                                ? 'Today'
                                : yesterday
                                ? 'Yesterday'
                                : '${_date.day} ${monthShort(_date.month)}',
                            tooltip: 'Change date',
                            onTap: _pickDate,
                          ),
                        ),
                        if (quickDay)
                          (
                            7,
                            QuickChip(
                              label: today ? 'Yesterday' : 'Today',
                              tooltip: today
                                  ? 'Change to yesterday'
                                  : 'Change to today',
                              onTap: () => _useDay(today ? 1 : 0),
                            ),
                          ),
                        (
                          7,
                          QuickChip(
                            icon: Icons.edit_note_rounded,
                            label: _title.text.trim().isEmpty
                                ? 'Note'
                                : _title.text.trim(),
                            tooltip: 'Add a note',
                            onTap: () => _openNote(),
                          ),
                        ),
                        (
                          7,
                          QuickChip(
                            icon: Icons.label_outline_rounded,
                            label: switch (_labels.length) {
                              0 => 'Label',
                              1 => _labels.first,
                              final n => '$n labels',
                            },
                            tooltip: _labels.isEmpty
                                ? 'Add a label'
                                : 'Change labels',
                            onTap: _labels.isEmpty
                                ? () => _addLabel(app)
                                : () => _toggleDetails(true),
                          ),
                        ),
                        (
                          0,
                          QuickChip(
                            icon: Icons.tune_rounded,
                            label: quickDay ? null : 'More',
                            tooltip: 'More record details',
                            onTap: () => _toggleDetails(true),
                          ),
                        ),
                      ].indexed) ...[
                        if (i > 0) const SizedBox(width: K.s2),
                        if (quickDay && flex == 0)
                          SizedBox(width: 48, child: chip)
                        else
                          Expanded(flex: math.max(flex, 7), child: chip),
                      ],
                    ],
                  ),
                  if (!shared &&
                      _transactionKind == TransactionKind.expense) ...[
                    const SizedBox(height: K.s2),
                    Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 280),
                        child: QuickChip(
                          key: const ValueKey('for-pill'),
                          icon: switch (spentForKey(_spentFor)) {
                            'me' => Icons.person_outline_rounded,
                            'household' => Icons.home_outlined,
                            '' => Icons.help_outline_rounded,
                            _ => Icons.group_outlined,
                          },
                          label: 'For: ${spentForLabel(_spentFor)}',
                          tooltip: 'Change who this expense is for',
                          onTap: () => _chooseSpentFor(app),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
          if (!_keypad)
            _sheet(_quickLog(app))
          else if (keypad > 0)
            _sheet(
              SizedBox(
                height: keypad,
                child: CalculatorKeys(
                  onPress: (key) => setState(() {
                    _amountTouched = true;
                    _calculator.press(key);
                  }),
                ),
              ),
            ),
        ],
      );
    },
  );

  /// Kept while the records are the same, because every letter asks again.
  List<LedgerTransaction>? _payeesFor;
  List<String> _payees = const [];

  List<String> _knownPayees(AppController app) {
    if (!identical(_payeesFor, app.transactions)) {
      _payeesFor = app.transactions;
      _payees = {
        ...usedPayees(app.transactions),
        for (final p in app.knownPeople) p.name,
      }.toList();
    }
    return _payees;
  }

  void _openNote() {
    _toggleDetails(true);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _noteFocus.requestFocus();
    });
  }

  Widget _sheet(Widget child) => Material(
    color: K.surface,
    shape: const RoundedRectangleBorder(
      borderRadius: BorderRadius.vertical(top: Radius.circular(K.rLg)),
    ),
    clipBehavior: Clip.antiAlias,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(K.pad, K.s3, K.pad, 0),
      child: child,
    ),
  );

  /// What this payee was saved as before, and whether to do it by itself.
  Widget _quickLog(AppController app) {
    final capture = _capture;
    final categories = [
      if (capture != null &&
          capture.refundOf == null &&
          _entry == EntryKind.expense)
        ...capture.categories,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Quick log'),
        if (categories.isNotEmpty)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              spacing: K.s2,
              children: [
                for (final c in categories)
                  ChoiceChip(
                    label: Text(c),
                    selected: _category.trim() == c,
                    onSelected: (_) => setState(() {
                      _category = c;
                      _categoryChosen = true;
                    }),
                  ),
              ],
            ),
          ),
        if (_entry != EntryKind.transfer && capture?.refundOf == null)
          SwitchListTile(
            title: const Text('Always use for this payee'),
            value: _always,
            onChanged: (v) => setState(() => _always = v),
          ),
      ],
    );
  }

  /// What else can be done with a saved record.
  List<(String, IconData, VoidCallback)> _actions(
    AppController app,
    LedgerTransaction t,
  ) => [
    if (t.status == RecordStatus.needsReview)
      (
        'Confirm record',
        Icons.check_circle_outline_rounded,
        () {
          app.revise(t, t.revised(status: RecordStatus.verified));
          Navigator.pop(context);
        },
      ),
    if ((t.workspaceId == 'me' || app.linked) &&
        _transactionKind == TransactionKind.expense &&
        t.refundOf == null &&
        app.refundable(t) > 0)
      (
        'Record refund',
        Icons.replay_rounded,
        () async {
          final p = await amountDialog(
            _page,
            'Refund received',
            maximum: app.refundable(t),
          );
          if (p != null && mounted) {
            app.refund(t, p);
            Navigator.pop(context);
          }
        },
      ),
    if (canSaveAsTemplate(t, app))
      (
        'Save as template',
        Icons.bookmark_add_outlined,
        () => _saveTemplate(app, t),
      ),
    if (canCloneRecord(t, app))
      (
        'Duplicate record',
        Icons.copy_rounded,
        () {
          Navigator.of(context).pushReplacement(
            SnappyPageRoute<void>(
              builder: (_) => EntryFormScreen.saved(t, copy: true),
            ),
          );
        },
      ),
  ];

  Widget _repaymentQuestion(
    AppController app,
    LedgerTransaction t,
    Debt debt,
  ) => KCard(
    color: K.notice.bg,
    borderColor: K.notice.fg.withValues(alpha: .25),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('Is this a repayment for ${debt.person}?', style: K.title),
        const SizedBox(height: 4),
        Text(
          debt.isClosed
              ? 'Matched by name on your debt history. Repayments do not count as income.'
              : '${_shown(app, debt.remainingPaise)} still open · Repayments update your net worth without counting as income.',
          style: K.small.copyWith(color: K.muted),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 6,
          children: [
            FilledButton(
              onPressed: () {
                app.resolveTransactionAsDebtRepayment(t, debt);
                Navigator.pop(context);
              },
              child: Text('Mark as repayment (${debt.person})'),
            ),
            OutlinedButton(
              onPressed: () {
                app.revise(t, t.revised(status: RecordStatus.verified));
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
  );

  Widget _header(AppController app) {
    final t = _saved;
    final kind = _transactionKind;
    final adjustment = t?.balanceAdjustmentPaise;
    final refund = t?.refundOf != null || _capture?.refundOf != null;
    final transfer = kind == TransactionKind.transfer;
    final oneSided = _isOneSided(app);
    final chosen = _chosen(app);
    final from = _accountName(app, chosen.from);
    final to = _accountName(app, chosen.to);
    final paise = _paise ?? 0;
    return RecordHeader(
      category: _effectiveCategory,
      icon: adjustment != null
          ? Icons.tune_rounded
          : transfer
          ? kindIcon(kind)
          : null,
      heading: adjustment != null
          ? recordHeading(t!)
          : t?.refundOf != null
          ? 'Refund'
          : transfer && !oneSided
          ? 'Transfer'
          : _effectiveTitle,
      route: !transfer
          ? null
          : adjustment != null || oneSided
          ? from ?? to ?? t!.accountLabel
          : '${from ?? 'Choose'} → ${to ?? 'Choose'}',
      amount: switch (kind) {
        _ when adjustment != null => money(
          adjustment,
          signed: true,
          showPaise: true,
        ),
        _ when refund => money(paise, signed: true),
        TransactionKind.income ||
        TransactionKind.repayment => money(paise, signed: true),
        TransactionKind.expense => money(-paise),
        TransactionKind.transfer => money(paise),
      },
      arrow: adjustment != null || transfer
          ? null
          : kind == TransactionKind.expense && !refund
          ? kindIcon(TransactionKind.expense)
          : kindIcon(TransactionKind.income),
      foreign: _foreignAllowed ? _foreignAmount?.display : null,
      onTap: _canEditAmount ? () => _toggleDetails(false) : null,
    );
  }

  /// The debt or split list a repayment pays back.
  Widget? _targetDetail(AppController app) {
    if (_transactionKind != TransactionKind.repayment || _isShared(app)) {
      return null;
    }
    const label = 'From debt or split';
    if (_canLinkRepayment(app)) {
      final targets = _repaymentTargets(app);
      if (targets.length < 2) return null;
      final chosen = targets
          .where((o) => o.value == _repaymentTarget)
          .firstOrNull;
      return EditRow(
        label,
        chosen?.label ?? 'Not linked',
        onTap: () => _chooseTarget(targets, chosen),
      );
    }
    final t = _saved!;
    final linked =
        app.debtRepaidBy(t)?.person ??
        (t.linkedListId == null ? null : app.listById(t.linkedListId!)?.name);
    return linked == null ? null : EditRow(label, linked);
  }

  /// Every field of the record, in the same order for a new and a saved one.
  List<Widget> _rows(AppController app) {
    final t = _saved;
    final kind = _transactionKind;
    final transfer = kind == TransactionKind.transfer;
    final adjustment = t?.balanceAdjustmentPaise != null;
    final chosen = _chosen(app);
    final from = _accountById(app, chosen.from);
    final to = _accountById(app, chosen.to);
    Widget account(String label, LedgerAccount? account, {bool to = false}) =>
        EditRow(
          label,
          _accountName(app, to ? chosen.to : chosen.from) ??
              (t == null || _kindChanged ? 'Choose' : t.accountLabel),
          note: account == null ? null : _balanceText(app, account),
          leading: account == null
              ? null
              : AccountBadge(account, size: 26, cornerMarker: false),
          onTap: _canEditAccounts && _accounts(app).isNotEmpty
              ? () => _chooseAccount(app, label, destination: to)
              : null,
        );
    final out =
        kind == TransactionKind.expense &&
        t?.refundOf == null &&
        _capture?.refundOf == null;
    return [
      if (adjustment)
        const EditRow('Category', 'Not income or spending')
      else if (!transfer)
        EditRow(
          'Category',
          _effectiveCategory,
          onTap: () => _chooseCategory(app),
        ),
      if (!_isShared(app) && kind == TransactionKind.expense)
        EditRow(
          'For',
          spentForLabel(_spentFor),
          onTap: () => _chooseSpentFor(app),
        ),
      if (_isOneSided(app))
        account(
          from != null ? 'Paid from' : 'Received in',
          from ?? to,
          to: from == null,
        )
      else if (transfer && !adjustment) ...[
        account('From account', from),
        account('To account', to, to: true),
        if (_canLeaveOut(app)) _recordsSwitch(app),
      ] else
        account(
          adjustment
              ? 'Account'
              : out
              ? 'Paid from'
              : 'Received in',
          from,
        ),
      ?_targetDetail(app),
      EditRow(
        'Amount',
        money(_paise ?? 0),
        onTap: _canEditAmount ? () => _toggleDetails(false) : null,
      ),
      if (_foreignAllowed || _foreignAmount != null)
        EditRow(
          'Currency',
          _foreignAmount?.display ?? 'INR',
          onTap: _foreignAllowed ? _editCurrency : null,
        ),
      EditRow('Date', recordDateLabel(_date), onTap: _pickDate),
      EditRow(
        'Time',
        MaterialLocalizations.of(context)
            .formatTimeOfDay(TimeOfDay.fromDateTime(_date)),
        onTap: _pickTime,
      ),
      EditRow('Status', recordStatusLabel(_status), onTap: _chooseStatus),
      if (!adjustment)
        EditRow(
          'Type',
          _kinds(app)[_entry] ?? kindLabel(kind),
          onTap: _kinds(app).length > 1 ? () => _chooseKind(app) : null,
        ),
    ];
  }

  Widget _detailsPanel(AppController app, bool shared) {
    final t = _saved;
    final split = _record?.split;
    final hasSplit = _record == null
        ? shared && _transactionKind == TransactionKind.expense
        : split != null;
    final paise = _paise;
    final repays = t != null && t.status == RecordStatus.needsReview
        ? app.lentDebtCandidatesForTransaction(t).firstOrNull
        : null;
    final actions = t == null
        ? const <(String, IconData, VoidCallback)>[]
        : _actions(app, t);
    return SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.only(bottom: 32),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          HeaderBlock(child: _header(app)),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.pad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (repays != null) ...[
                  const SizedBox(height: 14),
                  _repaymentQuestion(app, t!, repays),
                ],
                const SizedBox(height: K.s2),
                const SectionTitle('Details'),
                ...divided(_rows(app)),
                const SizedBox(height: K.s3),
                const SectionTitle('More details'),
                if (_hasPayee) ...[
                  TextField(
                    controller: _payee,
                    focusNode: _payeeFocus,
                    onChanged: (_) => _suggestCategory(),
                    textCapitalization: TextCapitalization.words,
                    decoration: InputDecoration(
                      labelText: _transactionKind == TransactionKind.expense
                          ? 'Paid to'
                          : 'Received from',
                      hintText: 'Shop or person (optional)',
                    ),
                  ),
                  PeopleSuggestions(
                    controller: _payee,
                    focusNode: _payeeFocus,
                    known: _knownPayees(app),
                    onPicked: (name) {
                      _payee.value = TextEditingValue(
                        text: name,
                        selection: TextSelection.collapsed(offset: name.length),
                      );
                      _suggestCategory();
                    },
                  ),
                  const SizedBox(height: K.s2),
                ],
                TextField(
                  controller: _title,
                  focusNode: _noteFocus,
                  onChanged: (_) => _suggestCategory(),
                  textCapitalization: TextCapitalization.sentences,
                  decoration: InputDecoration(
                    labelText: 'Note',
                    hintText: 'Add a note (optional)',
                  ),
                ),
                NoteSuggestions(
                  controller: _title,
                  focusNode: _noteFocus,
                  people:
                      _transactionKind != TransactionKind.transfer &&
                      t?.balanceAdjustmentPaise == null,
                  used: (typed) => noteSuggestions(
                    app.transactions,
                    typed,
                    kind: _transactionKind,
                  ),
                  onPicked: (note) {
                    _title.value = TextEditingValue(
                      text: note,
                      selection: TextSelection.collapsed(offset: note.length),
                    );
                    _suggestCategory();
                  },
                ),
                const SizedBox(height: K.s2),
                TransactionLabelsField(
                  labels: _labels,
                  onRemove: (label) => setState(
                    () => _labels = [
                      for (final item in _labels)
                        if (item != label) item,
                    ],
                  ),
                  onAdd: () => _addLabel(app),
                  suggestions: labelSuggestions(
                    app.transactions,
                    tags: app.tags,
                    category: _category,
                    chosen: _labels,
                    limit: 3,
                  ),
                  onSuggestion: (label) =>
                      setState(() => _labels = [..._labels, label]),
                ),
                if (shared || hasSplit) ...[
                  const SizedBox(height: K.s3),
                  const SectionTitle('Together'),
                  TransactionTogetherCard(
                    partnerName: app.link.partnerName ?? 'Partner',
                    showSplitDetails: hasSplit,
                    paidByMe: _paidByMe,
                    onPaidByChanged: hasSplit && t?.refundOf == null
                        ? (v) => setState(() => _paidByMe = v)
                        : null,
                    shareBps: split?.myShareBps ?? 5000,
                    yourSharePaise: hasSplit && paise != null
                        ? _share(app, paise)
                        : null,
                  ),
                ],
                if (actions.isNotEmpty) ...[
                  const SizedBox(height: K.s3),
                  const SectionTitle('Actions'),
                  for (final (label, icon, onTap) in actions)
                    ListTile(
                      leading: Icon(icon, color: K.text),
                      title: Text(label),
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
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final shared = _isShared(app);
    final away = _details != _startsWithDetails;
    return PopScope(
      canPop: !away && _typed == _asOpened,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) return;
        away ? _toggleDetails(_startsWithDetails) : _close();
      },
      child: PageTint.scope(
        color: _pageColor(app),
        child: Builder(
          builder: (context) {
            _page = context;
            return Scaffold(
              backgroundColor: _details ? null : context.tint,
              appBar: AppBar(
                title: _record != null && !_details
                    ? const PageTitle('Amount')
                    : _details || _capture != null
                    ? PageTitle(_heading)
                    : Semantics(header: true, label: _heading),
                leading: IconButton(
                  tooltip: !away
                      ? 'Close'
                      : _details
                      ? 'Back to calculator'
                      : 'Back to details',
                  icon: Icon(
                    away ? Icons.arrow_back_rounded : Icons.close_rounded,
                  ),
                  onPressed: () =>
                      away ? _toggleDetails(_startsWithDetails) : _close(),
                ),
                actions: [
                  // Out of thumb reach, so it is never tapped by mistake.
                  if (_saved case final saved? when _details)
                    IconButton(
                      tooltip: 'Delete record',
                      icon: const Icon(Icons.delete_outline_rounded),
                      onPressed: () => _delete(app, saved),
                    ),
                  if (!_details && _capture == null && _record == null)
                    // Large text leaves no room for the word beside a title.
                    if (MediaQuery.textScalerOf(context).scale(16) > 22)
                      IconButton(
                        tooltip: 'Templates',
                        color: K.onTint,
                        icon: const Icon(Icons.copy_all_rounded),
                        onPressed: _pickTemplate,
                      )
                    else
                      TextButton.icon(
                        style: TextButton.styleFrom(foregroundColor: K.onTint),
                        icon: const Icon(Icons.copy_all_rounded, size: 20),
                        label: const Text('Templates'),
                        onPressed: _pickTemplate,
                      ),
                ],
              ),
              bottomNavigationBar: SaveBar(
                label: _saved != null
                    ? 'Save changes'
                    : _record != null
                    ? 'Save copy'
                    : shared
                    ? 'Save to Together'
                    : 'Save record',
                tooltip: 'Save record',
                beside:
                    _record == null &&
                        _capture == null &&
                        widget.afterSave == null
                    ? Tooltip(
                        message: 'Save and add another',
                        excludeFromSemantics: true,
                        child: SoftButton(
                          label: 'Add another',
                          onPressed: () => _save(another: true),
                        ),
                      )
                    : null,
                onSave: _save,
                color: _details ? null : K.surface,
                line: _details,
              ),
              body: SafeArea(
                top: false,
                bottom: false,
                child: SnappySwitcher(
                  duration: kRouteDuration,
                  slideOffset: Offset(_details ? .05 : -.05, 0),
                  child: _details
                      ? KeyedSubtree(
                          key: const ValueKey('details'),
                          child: _detailsPanel(app, shared),
                        )
                      : KeyedSubtree(
                          key: const ValueKey('amount'),
                          child: _amountPanel(app, shared),
                        ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
