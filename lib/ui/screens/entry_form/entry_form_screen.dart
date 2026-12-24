import 'dart:math' as math;

import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/page_tint.dart';
import '../../common/sub_page.dart';
import '../../common/adaptive_pair.dart';
import '../../common/section_title.dart';
import '../../common/category_circle.dart';
import '../../../application/app_controller.dart';
import '../../../domain/categories.dart';
import '../../../domain/amount_calculator.dart';
import '../../../domain/debt.dart';
import '../../../domain/ledger.dart';
import '../../../domain/money.dart';
import '../../../domain/planner.dart';
import '../../../domain/quick_fill.dart';
import '../../common/account_identity.dart';
import '../../common/account_tile_color.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/category_picker.dart';
import '../../common/contact_picker.dart';
import '../../common/control_animation.dart';
import '../../common/glass_press.dart';
import '../../common/ledger_icons.dart';
import '../../common/notice.dart';
import '../../common/sheet_select_field.dart';
import '../../common/transaction_form_parts.dart';
import '../../theme.dart';
import 'transaction_template_picker.dart';
import '../../common/press_scale.dart';
import '../../common/thumb_bar.dart';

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
      ),
    ),
  );
}

class EntryFormScreen extends ConsumerStatefulWidget {
  const EntryFormScreen({
    super.key,
    required this.entry,
    this.template,
    this.captureId,
    this.accountId,
    this.toAccountId,
  });
  final PlannerItem? template;

  /// The accounts the form starts with.
  final String? accountId, toAccountId;

  /// Quick log mode: a detected payment prefills the form and saving
  /// records it against the capture in the private book.
  final String? captureId;
  final EntryKind entry;
  @override
  ConsumerState<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends ConsumerState<EntryFormScreen> {
  /// Inside the page's colour, so sheets and dialogs open in it too.
  late BuildContext _page;

  final _title = TextEditingController();
  final _calculator = AmountCalculator();
  bool _details = false;
  ForeignAmount? _foreignAmount;
  late EntryKind _entry = widget.entry;
  List<String> _labels = [];
  RecordStatus _status = RecordStatus.verified;
  bool _paidByMe = true;
  late String? _from = widget.accountId;
  late String? _to = widget.toAccountId;
  String _category = '';
  bool _categoryChosen = false;
  DateTime _date = DateTime.now();
  CaptureDraft? _capture;
  bool _always = false;
  String? _repaymentTarget;
  final _noteFocus = FocusNode();

  /// Hidden in quick log, where the amount is already known.
  late bool _keypad = widget.captureId == null;

  bool _isShared(AppController app) =>
      _capture == null &&
      _entry != EntryKind.repayment &&
      (_entry == EntryKind.shared ||
          (app.together && _entry != EntryKind.transfer));

  List<LedgerAccount> _accounts(AppController app, bool shared) =>
      app.activeAccountsFor(shared ? 'together' : 'me');

  /// Picks a valid account id, defaulting to the first of the list.
  String? _pick(String? chosen, List<LedgerAccount> list, {String? not}) {
    if (list.any((a) => a.id == chosen && a.id != not)) return chosen;
    for (final a in list) {
      if (a.id != not) return a.id;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    if (widget.template case final template?) _applyTemplate(template);
    if (widget.captureId case final id?) {
      final draft = ref.read(bookControllerProvider).captureDraft(id);
      if (draft != null) _applyCapture(draft);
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
    _category = draft.category;
    _categoryChosen = draft.category.trim().isNotEmpty;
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
    _noteFocus.dispose();
    super.dispose();
  }

  TransactionKind get _transactionKind => switch (_entry) {
    EntryKind.income => TransactionKind.income,
    EntryKind.transfer => TransactionKind.transfer,
    EntryKind.repayment => TransactionKind.repayment,
    _ => TransactionKind.expense,
  };

  String get _heading => switch (_capture) {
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

  String get _defaultCategory => switch (_transactionKind) {
    TransactionKind.income => 'Income',
    TransactionKind.transfer => 'Transfer',
    TransactionKind.repayment => 'Repayment',
    TransactionKind.expense => 'Other',
  };

  String get _effectiveCategory {
    if (_transactionKind == TransactionKind.transfer) return 'Transfer';
    final trimmed = _category.trim();
    return trimmed.isEmpty ? _defaultCategory : trimmed;
  }

  void _switchKind(EntryKind next) {
    if (_entry == next) return;
    HapticFeedback.selectionClick();
    final app = ref.read(bookControllerProvider);
    final wasShared = _isShared(app);
    setState(() {
      _entry = next;
      _category = '';
      _categoryChosen = false;
      _foreignAmount = null;
      if (next != EntryKind.repayment) _repaymentTarget = null;
      if (_isShared(app) != wasShared) _from = _to = null;
    });
  }

  void _save() {
    var resolved = false;
    setState(() => resolved = _calculator.finish());
    final paise = _calculator.amountPaise;
    if (!resolved || paise == null) {
      _toggleDetails(false);
      _keypad = true;
      if (resolved) {
        setState(() => _calculator.error = 'Enter an amount greater than zero');
      }
      return;
    }
    final app = ref.read(bookControllerProvider);
    final shared = _isShared(app);
    final kind = _transactionKind;
    final list = _accounts(app, shared);
    if ((_from != null && !list.any((a) => a.id == _from)) ||
        (kind == TransactionKind.transfer &&
            _to != null &&
            !list.any((a) => a.id == _to))) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Select an active account before saving.'),
        ),
      );
      return;
    }
    final account = _pick(_from, list);
    if (account == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Create an account first.')));
      return;
    }
    final to = _pick(_to, list, not: account);
    if (kind == TransactionKind.transfer && to == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Need at least two accounts for a transfer.'),
        ),
      );
      return;
    }
    String name(String? id) => list.firstWhere((a) => a.id == id).name;
    final capture = _capture;
    final refundOf = kind == TransactionKind.expense ? capture?.refundOf : null;
    final target = kind == TransactionKind.repayment && !shared
        ? _repaymentTarget
        : null;
    final debtTargetId = target != null && target.startsWith('debt:')
        ? target.substring(5)
        : null;
    final splitParts = target != null && target.startsWith('split:')
        ? target.substring(6).split(':')
        : null;
    final postings = switch (kind) {
      TransactionKind.income => [
        Posting(account, paise),
        Posting('income', -paise),
      ],
      TransactionKind.repayment => [
        Posting(account, paise),
        Posting('equity', -paise),
      ],
      TransactionKind.transfer => [
        Posting(account, -paise),
        Posting(to!, paise),
      ],
      TransactionKind.expense when refundOf != null => [
        Posting(account, paise),
        Posting('expense', -paise),
      ],
      TransactionKind.expense => [
        Posting(account, -paise),
        Posting('expense', paise),
      ],
    };
    final record = LedgerTransaction(
      id: 'u${DateTime.now().microsecondsSinceEpoch}',
      workspaceId: shared ? 'together' : 'me',
      refundOf: refundOf,
      title: _title.text.trim().isNotEmpty
          ? _title.text.trim()
          : capture != null && kind != TransactionKind.transfer
          ? capture.payee
          : _category.trim().isNotEmpty && kind != TransactionKind.transfer
          ? _category.trim()
          : kindLabel(kind),
      date: _date,
      kind: kind,
      labels: _labels,
      foreignAmount: !shared && _entry != EntryKind.transfer
          ? _foreignAmount
          : null,
      category: debtTargetId != null && _category.trim().isEmpty
          ? 'Debt repayment'
          : _effectiveCategory,
      accountLabel: switch (kind) {
        TransactionKind.transfer => '${name(account)} → ${name(to)}',
        _ => name(account),
      },
      status: _status,
      visibility: shared ? Visibility.shared : Visibility.private,
      split: shared && kind == TransactionKind.expense
          ? Split(paidByMe: _paidByMe)
          : null,
      settlesDebtId: debtTargetId,
      postings: postings,
    );
    if (capture == null) {
      app.addTransaction(record);
    } else if (!app.recordCapture(capture.captureId, record, always: _always)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('This payment is already recorded.')),
      );
      Navigator.pop(context);
      return;
    }
    if (debtTargetId != null) {
      app.applyDebtRepaymentProgress(debtTargetId, paise, date: _date);
    } else if (splitParts != null && splitParts.length == 2) {
      final listId = splitParts[0];
      final fromMemberId = splitParts[1];
      final meMember = app
          .membersForList(listId)
          .where((m) => m.isMe)
          .firstOrNull;
      if (meMember != null) {
        app.recordSplitPayment(
          listId: listId,
          fromMemberId: fromMemberId,
          toMemberId: meMember.id,
          amountPaise: paise,
          date: _date,
          note: record.title,
          matchTransaction: record,
        );
      }
    }
    HapticFeedback.mediumImpact();
    FocusManager.instance.primaryFocus?.unfocus();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(content: Text(shared ? 'Saved to Together.' : 'Record saved')),
    );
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
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _details = show);
  }

  /// The page takes the colour of the account the money leaves or lands in.
  Color _pageColor(AppController app, bool shared) {
    if (shared) return PageTint.together;
    final list = _accounts(app, shared);
    final i = list.indexWhere((a) => a.id == _pick(_from, list));
    return i < 0 ? PageTint.slate : accountTileColor(list[i], i);
  }

  Future<void> _chooseCategory(AppController app) async {
    final picked = await pickCategory(
      _page,
      kind: _transactionKind,
      history: app.transactions,
      selected: _category,
      suggested: categoryForTitle(
        _title.text,
        _transactionKind,
        app.transactions,
        skip: app.tags.hidesCategory,
      ),
    );
    if (picked != null && mounted) {
      setState(() {
        _category = picked.trim();
        _categoryChosen = true;
      });
    }
  }

  /// Fills the category from the note until the owner picks one.
  void _suggestCategory() => setState(() {
    if (_categoryChosen ||
        _transactionKind == TransactionKind.transfer ||
        _transactionKind == TransactionKind.repayment) {
      return;
    }
    _category =
        categoryForTitle(
          _title.text,
          _transactionKind,
          ref.read(bookControllerProvider).transactions,
          skip: ref.read(bookControllerProvider).tags.hidesCategory,
        ) ??
        '';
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
    bool shared,
    String title, {
    bool destination = false,
  }) async {
    final list = _accounts(app, shared);
    final from = _pick(_from, list);
    final transfer = _entry == EntryKind.transfer;
    final id = await showTransactionAccountSheet(
      _page,
      accounts: list,
      transactions: app.ledger.transactionsFor(shared ? 'together' : 'me'),
      showBalance: app.showBalance,
      title: title,
      selectedId: destination ? _pick(_to, list, not: from) : from,
      excludeId: destination ? from : null,
    );
    if (id == null || !mounted) return;
    setState(() {
      if (destination) {
        _to = id;
        return;
      }
      _from = id;
      if (transfer && _to == id) _to = _pick(null, list, not: id);
    });
  }

  /// Money others owe the owner that this repayment can settle.
  List<SheetSelectOption<String>> _repaymentTargets(AppController app) => [
    const SheetSelectOption(value: '', label: 'None (standalone)'),
    for (final d in app.debts.where(
      (d) => d.kind == DebtKind.lent && !d.isClosed,
    ))
      SheetSelectOption(
        value: 'debt:${d.id}',
        label: 'Debt · ${d.person} (${money(d.remainingPaise)} left)',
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
                    '${list.name} · ${fromM.name} (${money(tr.amountPaise)})',
                category: 'Split lists',
              ),
  ];

  Widget _tabs(AppController app) {
    final options = {
      if (!app.together || _entry != EntryKind.shared)
        EntryKind.expense: 'Expense',
      EntryKind.income: 'Income',
      if (!app.together) EntryKind.transfer: 'Transfer',
      if (!app.together || _entry == EntryKind.repayment)
        EntryKind.repayment: 'Repayment',
      if (_entry == EntryKind.shared ||
          (app.linked && !app.together && _capture == null))
        EntryKind.shared: 'Shared',
    };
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

  Widget _amount() {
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
          Text(words, textAlign: TextAlign.center, style: note),
        if (_foreignAmount case final foreign?)
          Text(
            '${foreign.display} · statement amount in INR',
            textAlign: TextAlign.center,
            style: note,
          ),
        if (!_keypad) Text('Tap to change the amount', style: note),
      ],
    );
    return _keypad
        ? figure
        : Semantics(
            button: true,
            child: PressInk(
              borderRadius: BorderRadius.circular(K.rSm),
              onTap: () => setState(() => _keypad = true),
              child: figure,
            ),
          );
  }

  /// The two or three choices every record needs, in one card.
  Widget _choices(AppController app, bool shared) {
    final list = _accounts(app, shared);
    final workspaceTx = app.ledger.transactionsFor(shared ? 'together' : 'me');
    final from = _pick(_from, list);
    final fromAccount = list.where((a) => a.id == from).firstOrNull;
    final to = _pick(_to, list, not: from);
    final toAccount = list.where((a) => a.id == to).firstOrNull;
    Widget account(String label, LedgerAccount? account, {bool to = false}) =>
        _ChoiceRow(
          leading: account == null
              ? const _ChoiceIcon(Icons.account_balance_outlined)
              : AccountBadge(account, size: 40, radius: K.s3),
          label: label,
          value: account?.name ?? 'Choose',
          trailing: account == null
              ? null
              : app.showBalance
              ? money(accountBalance(account, workspaceTx))
              : K.masked,
          onTap: () => _chooseAccount(app, shared, label, destination: to),
        );
    if (_entry == EntryKind.transfer) {
      return list.length < 2
          ? const Notice(
              'Add a second account to move money between accounts.',
              icon: Icons.swap_horiz_rounded,
            )
          : _ChoiceCard([
              account('From account', fromAccount),
              account('To account', toAccount, to: true),
            ]);
    }
    final category = _ChoiceRow(
      leading: _category.trim().isEmpty
          ? const _ChoiceIcon(Icons.category_outlined)
          : CategoryCircle(_category, size: 40),
      label: 'Category',
      value: _category.trim().isEmpty ? 'Choose' : _category,
      onTap: () => _chooseCategory(app),
    );
    if (_entry == EntryKind.repayment) {
      final targets = _repaymentTargets(app);
      if (targets.length > 1) {
        return _ChoiceCard([
          _targetRow(app, targets),
          account('Account', fromAccount),
        ]);
      }
    }
    if (_transactionKind != TransactionKind.expense) {
      return _ChoiceCard([category, account('Account', fromAccount)]);
    }
    final paise = _calculator.amountPaise;
    return _ChoiceCard([
      if (shared)
        _ChoiceRow(
          leading: const _ChoiceIcon(Icons.person_outline_rounded),
          label: 'Paid by',
          value: _paidByMe ? 'You' : app.link.partnerName ?? 'Partner',
          trailing: paise == null
              ? 'Split 50 / 50'
              : 'Your share ${money((paise * 5000 + 5000) ~/ 10000)}',
          onTap: () => _choosePaidBy(app),
        ),
      account('Account', fromAccount),
      category,
    ]);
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
    return _ChoiceRow(
      leading: const _ChoiceIcon(Icons.handshake_outlined),
      label: 'From debt or split',
      value: debt?.person ?? chosen?.label ?? 'Not linked',
      trailing: debt == null ? null : '${money(debt.remainingPaise)} left',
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
    setState(
      () => _repaymentTarget = picked.value.isEmpty ? null : picked.value,
    );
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
      final today = DateUtils.isSameDay(_date, DateTime.now());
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
                  _amount(),
                  const SizedBox(height: K.s4),
                  _choices(app, shared),
                  const SizedBox(height: K.s3),
                  Row(
                    children: [
                      for (final (i, chip) in [
                        _QuickChip(
                          icon: Icons.calendar_today_outlined,
                          label: today
                              ? 'Today'
                              : '${_date.day} ${monthShort(_date.month)}',
                          tooltip: 'Change date',
                          onTap: _pickDate,
                        ),
                        _QuickChip(
                          icon: Icons.edit_note_rounded,
                          label: _title.text.trim().isEmpty
                              ? 'Note'
                              : _title.text.trim(),
                          tooltip: 'Add a note',
                          onTap: () => _openNote(),
                        ),
                        _QuickChip(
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
                        _QuickChip(
                          icon: Icons.tune_rounded,
                          label: 'More',
                          tooltip: 'More record details',
                          onTap: () => _toggleDetails(true),
                        ),
                      ].indexed) ...[
                        if (i > 0) const SizedBox(width: K.s2),
                        Expanded(child: chip),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ),
          if (!_keypad)
            _sheet(_quickLog(app))
          else if (keypad > 0)
            _sheet(SizedBox(height: keypad, child: _keys())),
        ],
      );
    },
  );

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

  Widget _keys() => Row(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Expanded(
        flex: 9,
        child: Column(
          children: [
            for (final row in const [
              ['1', '2', '3'],
              ['4', '5', '6'],
              ['7', '8', '9'],
              ['.', '0', '⌫'],
            ])
              Expanded(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [for (final key in row) Expanded(child: _key(key))],
                ),
              ),
          ],
        ),
      ),
      const SizedBox(width: K.s1),
      Expanded(
        flex: 2,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: K.soft,
            borderRadius: BorderRadius.circular(K.rSm),
          ),
          child: Column(
            children: [
              for (final key in const ['÷', '×', '−', '+', '='])
                Expanded(child: _key(key)),
            ],
          ),
        ),
      ),
    ],
  );

  Widget _key(String key) {
    final label = switch (key) {
      '⌫' => 'Delete digit',
      '=' => 'Calculate',
      _ => key,
    };
    void press([String? value]) {
      HapticFeedback.selectionClick();
      setState(() => _calculator.press(value ?? key));
    }

    final clear = key == '⌫';
    final digit = '0123456789.'.contains(key);
    return Semantics(
      button: true,
      label: label,
      hint: clear ? 'Long press to clear' : null,
      onTap: press,
      onLongPress: clear ? () => press('AC') : null,
      excludeSemantics: true,
      child: GlassPress(
        onTap: press,
        onLongPress: clear ? () => press('AC') : null,
        child: Center(
          child: clear
              ? Icon(Icons.backspace_outlined, color: K.text, size: 22)
              : Text(
                  key,
                  textScaler: MediaQuery.textScalerOf(context)
                      .clamp(maxScaleFactor: 1.4),
                  style: TextStyle(
                    color: digit ? K.text : K.muted,
                    fontSize: digit ? 26 : 22,
                    fontWeight: FontWeight.w500,
                  ),
                ),
        ),
      ),
    );
  }

  Widget _detailsPanel(AppController app, bool shared) {
    final kind = _transactionKind;
    final transfer = kind == TransactionKind.transfer;
    final targets = kind == TransactionKind.repayment && !shared
        ? _repaymentTargets(app)
        : const <SheetSelectOption<String>>[];
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(_date));
    const gap = SizedBox(height: K.s3);
    return ColoredBox(
      color: K.canvas,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(K.pad, K.pad, K.pad, 28),
        children: [
          TextField(
            controller: _title,
            focusNode: _noteFocus,
            onChanged: (_) => _suggestCategory(),
            textCapitalization: TextCapitalization.sentences,
            decoration: InputDecoration(
              labelText: 'Note',
              hintText: 'Add a note (optional)',
              suffixIcon: transfer
                  ? null
                  : ContactPickerIconButton(
                      onPressed: () async {
                        final picked = await pickContactName(
                          _page,
                          ref.read(deviceServicesProvider),
                        );
                        if (picked != null && mounted) {
                          _title.text = picked;
                          _suggestCategory();
                        }
                      },
                    ),
            ),
          ),
          gap,
          AdaptivePair(
            top: true,
            primary: TransactionPickerRow(
              label: 'Date',
              value: recordDateLabel(_date),
              trailingIcon: Icons.calendar_today_outlined,
              onTap: _pickDate,
            ),
            secondary: TransactionPickerRow(
              label: 'Time',
              value: time,
              trailingIcon: Icons.schedule_rounded,
              onTap: _pickTime,
            ),
          ),
          if (!shared && !transfer) ...[
            gap,
            TransactionPickerRow(
              label: 'Currency',
              value: _foreignAmount?.display ?? 'INR',
              onTap: _editCurrency,
            ),
          ],
          if (targets.length > 1) ...[
            gap,
            SheetSelectField<String>(
              value: targets.any((o) => o.value == _repaymentTarget)
                  ? _repaymentTarget
                  : '',
              labelText: 'Link to debt or split (optional)',
              options: targets,
              onChanged: (v) => setState(
                () => _repaymentTarget = v == null || v.isEmpty ? null : v,
              ),
            ),
            gap,
            TransactionPickerRow(
              label: 'Category',
              value: _effectiveCategory,
              onTap: () => _chooseCategory(app),
            ),
          ],
          gap,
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
          gap,
          TransactionStatusField(
            value: _status,
            onChanged: (next) => setState(() => _status = next),
          ),
          if (!shared && !transfer) ...[
            const SizedBox(height: K.s4),
            const Notice(
              'Foreign currency? Choose it above, then use the calculator '
              'for the INR amount charged.',
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final shared = _isShared(app);
    final heading = Semantics(header: true, child: Text(_heading));
    return PopScope(
      canPop: !_details,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _details) _toggleDetails(false);
      },
      child: PageTint.scope(
        color: _pageColor(app, shared),
        child: Builder(
          builder: (context) {
            _page = context;
            return Scaffold(
              backgroundColor: _details ? K.canvas : context.tint,
              appBar: AppBar(
                title: _details
                    ? const PageTitle('More details')
                    : _capture != null
                    ? heading
                    : Semantics(header: true, label: _heading),
                leading: IconButton(
                  tooltip: _details ? 'Back to calculator' : 'Close',
                  icon: Icon(
                    _details ? Icons.arrow_back_rounded : Icons.close_rounded,
                  ),
                  onPressed: () =>
                      _details ? _toggleDetails(false) : Navigator.pop(context),
                ),
                actions: [
                  if (!_details && _capture == null)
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
                label: shared ? 'Save to Together' : 'Save record',
                tooltip: 'Save record',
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

/// White card on the page colour. With two rows an arrow joins them.
class _ChoiceCard extends StatelessWidget {
  const _ChoiceCard(this.rows);
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Material(
    color: K.surface,
    borderRadius: BorderRadius.circular(K.rMd),
    clipBehavior: Clip.antiAlias,
    child: Column(
      children: [
        for (final (i, row) in rows.indexed) ...[
          if (i > 0)
            SizedBox(
              height: 1,
              child: Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.center,
                children: [
                  Positioned.fill(
                    left: 66,
                    child: ColoredBox(color: K.divider),
                  ),
                  if (rows.length == 2)
                    Positioned(
                      top: -15,
                      child: CircleAvatar(
                        radius: 16,
                        backgroundColor: context.tint,
                        child: const Icon(
                          Icons.arrow_downward_rounded,
                          size: 18,
                          color: K.onTint,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          row,
        ],
      ],
    ),
  );
}

class _ChoiceIcon extends StatelessWidget {
  const _ChoiceIcon(this.icon);
  final IconData icon;

  @override
  Widget build(BuildContext context) => CircleAvatar(
    radius: 20,
    backgroundColor: context.tint,
    child: Icon(icon, color: K.onTint, size: 21),
  );
}

class _ChoiceRow extends StatelessWidget {
  const _ChoiceRow({
    required this.leading,
    required this.label,
    required this.value,
    required this.onTap,
    this.trailing,
  });
  final Widget leading;
  final String label, value;
  final String? trailing;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(14) > 19;
    final note = trailing == null
        ? null
        : Text(
            trailing!,
            style: K.small.copyWith(
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
          );
    return Semantics(
      button: true,
      child: PressInk(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(14, 11, K.s3, 11),
          child: Row(
            children: [
              leading,
              const SizedBox(width: K.s3),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(label, style: K.label),
                    Text(
                      value,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: K.title,
                    ),
                    if (large) ?note,
                  ],
                ),
              ),
              if (!large && note != null) ...[
                const SizedBox(width: K.s2),
                note,
              ],
              const SizedBox(width: K.s1),
              Icon(Icons.expand_more_rounded, color: K.text, size: 22),
            ],
          ),
        ),
      ),
    );
  }
}

/// A small choice on the page colour, above the keypad.
class _QuickChip extends StatelessWidget {
  const _QuickChip({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final String label, tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      child: Material(
        color: K.onTintFill,
        borderRadius: BorderRadius.circular(K.s3),
        clipBehavior: Clip.antiAlias,
        child: PressInk(
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 48),
            padding: const EdgeInsets.symmetric(horizontal: 6),
            alignment: Alignment.center,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 18, color: K.onTint),
                  const SizedBox(width: 6),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 74),
                    child: Text(
                      label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: K.label.copyWith(
                        color: K.onTint,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
