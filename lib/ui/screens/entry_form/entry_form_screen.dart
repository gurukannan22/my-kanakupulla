import 'dart:math' as math;

import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
import '../../common/eyebrow.dart';
import '../../common/glass_press.dart';
import '../../common/k_card.dart';
import '../../common/ledger_icons.dart';
import '../../common/notice.dart';
import '../../common/sheet_select_field.dart';
import '../../common/transaction_form_parts.dart';
import '../../theme.dart';
import 'transaction_template_picker.dart';
import '../../common/press_scale.dart';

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
  });
  final PlannerItem? template;

  /// Quick log mode: a detected payment prefills the form and saving
  /// records it against the capture in the private book.
  final String? captureId;
  final EntryKind entry;
  @override
  ConsumerState<EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends ConsumerState<EntryFormScreen> {
  final _title = TextEditingController();
  final _calculator = AmountCalculator();
  bool _details = false;
  ForeignAmount? _foreignAmount;
  late EntryKind _entry = widget.entry;
  List<String> _labels = [];
  RecordStatus _status = RecordStatus.verified;
  bool _paidByMe = true;
  String? _from;
  String? _to;
  String _category = '';
  bool _categoryChosen = false;
  DateTime _date = DateTime.now();
  CaptureDraft? _capture;
  bool _always = false;
  String? _repaymentTarget;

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
    _details = true;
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
    final template = await chooseTransactionTemplate(context, ref);
    if (mounted && template != null) setState(() => _applyTemplate(template));
  }

  @override
  void dispose() {
    _title.dispose();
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

  void _switchKind(TransactionKind kind) {
    final next = switch (kind) {
      TransactionKind.income => EntryKind.income,
      TransactionKind.expense => EntryKind.expense,
      TransactionKind.transfer => EntryKind.transfer,
      TransactionKind.repayment => EntryKind.repayment,
    };
    if (_entry == next) return;
    setState(() {
      _entry = next;
      _category = '';
      _categoryChosen = false;
      _foreignAmount = null;
      if (kind != TransactionKind.repayment) _repaymentTarget = null;
    });
  }

  void _save() {
    var resolved = false;
    setState(() => resolved = _calculator.finish());
    final paise = _calculator.amountPaise;
    if (!resolved || paise == null) {
      _toggleDetails(false);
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
      context,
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
  Color _pageColor = K.transfer;

  void _syncPageColor(AppController app, bool shared) {
    final list = _accounts(app, shared);
    final id = _pick(_from, list);
    final i = list.indexWhere((a) => a.id == id);
    _pageColor = i < 0 ? K.transfer : accountTileColor(list[i], i);
  }

  Future<void> _chooseCategory(AppController app) async {
    final picked = await pickCategory(
      context,
      kind: _transactionKind,
      history: app.transactions,
      selected: _category,
      suggested: categoryForTitle(
        _title.text,
        _transactionKind,
        app.transactions,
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
        ) ??
        '';
  });

  Future<void> _addLabel(AppController app) async {
    final suggestions = labelSuggestions(app.transactions, category: _category);
    final label = await showAddLabelDialog(
      context,
      existing: _labels,
      suggestions: suggestions,
    );
    if (label == null || !mounted) return;
    if (_labels.any((l) => l.toLowerCase() == label.toLowerCase())) return;
    setState(() => _labels = [..._labels, label]);
  }

  Future<void> _pickDate() async {
    final picked = await showDatePicker(
      context: context,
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
      context: context,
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

  Color get _barColor => transactionHeaderColor(_pageColor);

  Widget _picker(
    String label,
    String value,
    VoidCallback? onTap, {
    LedgerAccount? account,
    IconData? icon,
    String? subtitle,
  }) => GlassPress(
    haptic: true,
    onTap: onTap,
    child: Material(
      color: Colors.white.withValues(alpha: .13),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(K.rMd),
        side: BorderSide(color: Colors.white.withValues(alpha: .18)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 10),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white.withValues(alpha: .74),
                fontSize: 11,
                fontWeight: FontWeight.w500,
              ),
            ),
            const SizedBox(height: 4),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                if (account != null) ...[
                  AccountBadge(account, size: 18),
                  const SizedBox(width: 5),
                ] else if (icon != null) ...[
                  Icon(icon, size: 15, color: Colors.white),
                  const SizedBox(width: 5),
                ],
                Flexible(
                  child: Text(
                    value.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13.5,
                      fontWeight: FontWeight.w600,
                      letterSpacing: .3,
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 16,
                  color: Colors.white.withValues(alpha: .8),
                ),
              ],
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 3),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: .86),
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ],
        ),
      ),
    ),
  );

  String _accountBalanceText(
    LedgerAccount? account,
    List<LedgerTransaction> transactions,
    bool showBalance,
  ) {
    if (account == null) return '';
    return showBalance
        ? money(accountBalance(account, transactions))
        : K.masked;
  }

  Widget _amountPanel(AppController app, bool shared) {
    final options = {
      EntryKind.income: ('INCOME', Icons.south_west_rounded),
      EntryKind.expense: ('EXPENSE', Icons.north_east_rounded),
      if (!app.together)
        EntryKind.transfer: ('TRANSFER', Icons.swap_horiz_rounded),
      if (!app.together || _entry == EntryKind.repayment)
        EntryKind.repayment: ('REPAYMENT', Icons.call_received_rounded),
    };
    final raw = _calculator.input;
    final parts = raw.split('.');
    final amount = raw.isEmpty
        ? '0'
        : '${groupIndianDigits(parts.first.replaceFirst('-', ''))}'
              '${parts.length == 2 ? '.${parts.last}' : ''}';
    final sign = raw.startsWith('-')
        ? '−'
        : switch (_entry) {
            EntryKind.expense || EntryKind.shared => '−',
            EntryKind.income || EntryKind.repayment => '+',
            EntryKind.transfer => '',
          };
    final list = _accounts(app, shared);
    final workspaceTx = app.ledger.transactionsFor(shared ? 'together' : 'me');
    final transfer = _entry == EntryKind.transfer;
    final from = _pick(_from, list);
    final to = _pick(_to, list, not: from);
    LedgerAccount? accountFor(String? id) =>
        list.where((a) => a.id == id).firstOrNull;
    final fromAccount = accountFor(from);
    final toAccount = accountFor(to);
    const white70 = Color(0xb3ffffff);
    final keypadHeight = (MediaQuery.sizeOf(context).height * .42).clamp(
      244.0,
      368.0,
    );
    return LayoutBuilder(
      builder: (context, box) {
        // Leave room for the tabs, utility bar and amount when the screen is
        // short (small phone, large text, or a keyboard is open); drop the
        // keypad entirely rather than overflow.
        final room = box.maxHeight - 54 - 44 - 110;
        final keypad = room >= 160 ? math.min(keypadHeight, room) : 0.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_entry != EntryKind.shared)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                child: Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: .16),
                    borderRadius: BorderRadius.circular(K.rMd),
                  ),
                  child: LayoutBuilder(
                    builder: (context, stripBox) {
                      final showIcons =
                          stripBox.maxWidth >= (options.length > 3 ? 460 : 280);
                      final reduced = MediaQuery.disableAnimationsOf(context);
                      return Row(
                        children: [
                          for (final o in options.entries)
                            Expanded(
                              child: Semantics(
                                button: true,
                                selected: o.key == _entry,
                                child: AnimatedContainer(
                                  duration: reduced
                                      ? Duration.zero
                                      : kSnapDuration,
                                  curve: kSnapCurve,
                                  decoration: BoxDecoration(
                                    color: o.key == _entry
                                        ? Colors.white.withValues(alpha: .22)
                                        : Colors.transparent,
                                    borderRadius: BorderRadius.circular(K.rSm),
                                  ),
                                  child: Material(
                                    type: MaterialType.transparency,
                                    borderRadius: BorderRadius.circular(K.rSm),
                                    clipBehavior: Clip.antiAlias,
                                    child: PressInk(
                                      onTap: () => setState(() {
                                        if (_entry == o.key) return;
                                        HapticFeedback.selectionClick();
                                        _entry = o.key;
                                        _category = '';
                                        _foreignAmount = null;
                                        if (o.key != EntryKind.repayment) {
                                          _repaymentTarget = null;
                                        }
                                      }),
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minHeight: 38,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 6,
                                          vertical: 6,
                                        ),
                                        alignment: Alignment.center,
                                        child: Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            if (showIcons) ...[
                                              Icon(
                                                o.value.$2,
                                                size: 14,
                                                color: o.key == _entry
                                                    ? Colors.white
                                                    : white70,
                                              ),
                                              const SizedBox(width: 4),
                                            ],
                                            Flexible(
                                              child: FittedBox(
                                                fit: BoxFit.scaleDown,
                                                child: Text(
                                                  o.value.$1,
                                                  maxLines: 1,
                                                  style: TextStyle(
                                                    color: o.key == _entry
                                                        ? Colors.white
                                                        : white70,
                                                    fontSize: 12,
                                                    fontWeight: o.key == _entry
                                                        ? FontWeight.w700
                                                        : FontWeight.w500,
                                                    letterSpacing: .5,
                                                  ),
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
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 6, 46, 10),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (_calculator.pending case final pending?)
                            Text(
                              pending,
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                color: white70,
                                fontSize: 16,
                              ),
                            ),
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              SizedBox(
                                width: 28,
                                child: Text(
                                  sign,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 34,
                                    fontWeight: FontWeight.w300,
                                  ),
                                ),
                              ),
                              Expanded(
                                child: FittedBox(
                                  alignment: Alignment.centerRight,
                                  fit: BoxFit.scaleDown,
                                  child: Text(
                                    amount,
                                    semanticsLabel: '$sign₹$amount',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 58,
                                      fontWeight: FontWeight.w300,
                                      height: 1.12,
                                      fontFeatures: [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              if (!shared && !transfer)
                                Tooltip(
                                  message: 'Choose currency',
                                  child: Material(
                                    color: Colors.white.withValues(alpha: .16),
                                    borderRadius: BorderRadius.circular(K.rLg),
                                    clipBehavior: Clip.antiAlias,
                                    child: PressInk(
                                      onTap: _editCurrency,
                                      child: Container(
                                        constraints: const BoxConstraints(
                                          minHeight: 40,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 6,
                                        ),
                                        child: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: [
                                            Text(
                                              _foreignAmount?.display ?? 'INR',
                                              style: const TextStyle(
                                                color: Colors.white,
                                                fontSize: 15,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            const SizedBox(width: 2),
                                            Icon(
                                              Icons.keyboard_arrow_down_rounded,
                                              size: 16,
                                              color: Colors.white.withValues(
                                                alpha: .85,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                )
                              else
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 6,
                                  ),
                                  decoration: BoxDecoration(
                                    color: Colors.white.withValues(alpha: .14),
                                    borderRadius: BorderRadius.circular(K.rLg),
                                  ),
                                  child: const Text(
                                    'INR',
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          if (_foreignAmount != null) ...[
                            const SizedBox(height: 4),
                            const Text(
                              'Statement amount in INR',
                              textAlign: TextAlign.right,
                              style: TextStyle(color: white70, fontSize: 12),
                            ),
                          ],
                          if (_calculator.error case final error?) ...[
                            const SizedBox(height: 6),
                            Text(
                              error,
                              textAlign: TextAlign.right,
                              style: const TextStyle(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                          const SizedBox(height: 14),
                          if (transfer && list.length < 2)
                            const Notice(
                              'Add a second account to move money between accounts.',
                              icon: Icons.swap_horiz_rounded,
                            )
                          else
                            IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  Expanded(
                                    child: _picker(
                                      transfer ? 'From account' : 'Account',
                                      fromAccount?.name ?? 'Choose',
                                      () async {
                                        final id =
                                            await showTransactionAccountSheet(
                                              context,
                                              accounts: list,
                                              transactions: workspaceTx,
                                              showBalance: app.showBalance,
                                              title: transfer
                                                  ? 'From account'
                                                  : 'Account',
                                              selectedId: from,
                                            );
                                        if (id != null && mounted) {
                                          setState(() {
                                            _from = id;
                                            if (transfer && _to == id) {
                                              _to = _pick(null, list, not: id);
                                            }
                                          });
                                        }
                                      },
                                      account: fromAccount,
                                      subtitle: _accountBalanceText(
                                        fromAccount,
                                        workspaceTx,
                                        app.showBalance,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: transfer
                                        ? _picker(
                                            'To account',
                                            toAccount?.name ?? 'Choose',
                                            () async {
                                              final id =
                                                  await showTransactionAccountSheet(
                                                    context,
                                                    accounts: list,
                                                    transactions: workspaceTx,
                                                    showBalance:
                                                        app.showBalance,
                                                    title: 'To account',
                                                    selectedId: to,
                                                    excludeId: from,
                                                  );
                                              if (id != null && mounted) {
                                                setState(() => _to = id);
                                              }
                                            },
                                            account: toAccount,
                                            subtitle: _accountBalanceText(
                                              toAccount,
                                              workspaceTx,
                                              app.showBalance,
                                            ),
                                          )
                                        : _picker(
                                            'Category',
                                            _category.isEmpty
                                                ? 'Choose'
                                                : _category,
                                            () => _chooseCategory(app),
                                            icon: _category.trim().isEmpty
                                                ? Icons.category_outlined
                                                : categoryIcon(_category),
                                          ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  // Right-edge tab that slides to the details page.
                  Positioned(
                    right: 0,
                    top: 18,
                    child: Tooltip(
                      message: 'More record details',
                      child: Semantics(
                        button: true,
                        label: 'More record details',
                        excludeSemantics: true,
                        child: Material(
                          color: Colors.white,
                          elevation: 2,
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(K.rLg),
                          ),
                          child: PressInk(
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(K.rLg),
                            ),
                            onTap: () => _toggleDetails(true),
                            child: SizedBox(
                              width: 34,
                              height: 48,
                              child: Icon(
                                Icons.chevron_left_rounded,
                                color: _pageColor,
                                size: 24,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Material(
              color: Color.lerp(_pageColor, Colors.black, .12),
              child: SizedBox(
                height: 42,
                child: LayoutBuilder(
                  builder: (context, barBox) {
                    final showIcons = barBox.maxWidth >= 280;
                    return Row(
                      children: [
                        if (!transfer) ...[
                          Expanded(
                            child: PressInk(
                              onTap: _pickTemplate,
                              child: Center(
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    if (showIcons) ...[
                                      const Icon(
                                        Icons.bookmark_outline_rounded,
                                        color: Colors.white,
                                        size: 15,
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    const Flexible(
                                      child: Text(
                                        'TEMPLATES',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: Colors.white,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w600,
                                          letterSpacing: .7,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                          Container(
                            width: 1,
                            margin: const EdgeInsets.symmetric(vertical: 10),
                            color: Colors.white.withValues(alpha: .28),
                          ),
                        ],
                        Expanded(
                          child: PressInk(
                            onTap: () => _toggleDetails(true),
                            child: Center(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  if (showIcons) ...[
                                    const Icon(
                                      Icons.tune_rounded,
                                      color: Colors.white,
                                      size: 15,
                                    ),
                                    const SizedBox(width: 6),
                                  ],
                                  Flexible(
                                    child: Text(
                                      transfer
                                          ? 'MORE DETAILS · NOTE & DATE'
                                          : 'MORE DETAILS',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                        letterSpacing: .7,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ),
            if (keypad > 0)
              Container(
                height: keypad,
                decoration: BoxDecoration(
                  border: Border(top: BorderSide(color: K.divider)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      flex: 7,
                      child: ColoredBox(
                        color: K.surface,
                        child: Column(
                          children: [
                            for (final row in const [
                              ['7', '8', '9'],
                              ['4', '5', '6'],
                              ['1', '2', '3'],
                              ['.', '0', '⌫'],
                            ])
                              Expanded(
                                child: Row(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  children: [
                                    for (final key in row)
                                      Expanded(child: _key(key)),
                                  ],
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    VerticalDivider(width: 1, color: K.divider),
                    Expanded(
                      flex: 2,
                      child: ColoredBox(
                        color: K.pick(
                          const Color(0xff141414),
                          const Color(0xffeaedf0),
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
                ),
              ),
          ],
        );
      },
    );
  }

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
    final keyColor = K.muted;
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
              ? Icon(Icons.backspace_outlined, color: keyColor, size: 22)
              : Text(
                  key,
                  style: TextStyle(
                    color: keyColor,
                    fontSize: 26,
                    fontWeight: FontWeight.w300,
                  ),
                ),
        ),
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

  Widget _detailsPanel(AppController app, bool shared) {
    final list = _accounts(app, shared);
    final workspaceTx = app.ledger.transactionsFor(shared ? 'together' : 'me');
    final kind = _transactionKind;
    final transfer = kind == TransactionKind.transfer;
    final fromId = _pick(_from, list);
    final toId = _pick(_to, list, not: fromId);
    LedgerAccount? accountFor(String? id) =>
        list.where((a) => a.id == id).firstOrNull;
    final fromAccount = accountFor(fromId);
    final toAccount = accountFor(toId);
    final partner = app.link.partnerName ?? 'Partner';
    final paise = _calculator.amountPaise;
    final signedPreview = switch (paise) {
      final value? => switch (kind) {
        TransactionKind.income ||
        TransactionKind.repayment => money(value, signed: true),
        TransactionKind.expense => money(-value),
        TransactionKind.transfer => money(value),
      },
      null => '₹0',
    };
    final amountDisplay = paise == null ? '₹0' : money(paise);
    final heroTitle = _title.text.trim().isNotEmpty
        ? _title.text.trim()
        : (transfer
              ? 'Transfer'
              : (_category.trim().isNotEmpty
                    ? _category.trim()
                    : kindLabel(kind)));
    final route = transfer
        ? '${fromAccount?.name ?? ''} → ${toAccount?.name ?? ''}'
        : (fromAccount?.name ?? '');
    final time = MaterialLocalizations.of(context)
        .formatTimeOfDay(TimeOfDay.fromDateTime(_date));

    final repaymentTargets = kind == TransactionKind.repayment && !shared
        ? <SheetSelectOption<String>>[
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
          ]
        : const <SheetSelectOption<String>>[];

    return ColoredBox(
      color: K.canvas,
      child: ListView(
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        padding: const EdgeInsets.fromLTRB(K.pad, K.pad, K.pad, 28),
        children: [
          TransactionHeroCard(
            kind: kind,
            category: _effectiveCategory,
            heading: heroTitle,
            accounts: [?fromAccount, if (transfer) ?toAccount],
            route: route,
            amountText: signedPreview,
            amountColor: switch (kind) {
              TransactionKind.income || TransactionKind.repayment => K.positive,
              TransactionKind.expense => K.destructive,
              TransactionKind.transfer => K.transfer,
            },
            status: _status,
            isShared: shared,
            foreignDisplay: !shared && !transfer
                ? _foreignAmount?.display
                : null,
            onAmountTap: () => _toggleDetails(false),
          ),
          const SizedBox(height: 18),
          const Eyebrow('DETAILS'),
          const SizedBox(height: 8),
          KCard(
            borderColor: K.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (_entry != EntryKind.shared) ...[
                  TransactionKindStrip(
                    selected: kind,
                    allowTransfer: !app.together,
                    allowRepayment:
                        !app.together || kind == TransactionKind.repayment,
                    onChanged: _switchKind,
                  ),
                  const SizedBox(height: 14),
                ],
                if (kind == TransactionKind.repayment &&
                    repaymentTargets.length > 1) ...[
                  SheetSelectField<String>(
                    value:
                        repaymentTargets.any((o) => o.value == _repaymentTarget)
                        ? _repaymentTarget
                        : '',
                    labelText: 'Link to debt or split (optional)',
                    options: repaymentTargets,
                    onChanged: (v) {
                      setState(() {
                        _repaymentTarget = v == null || v.isEmpty ? null : v;
                      });
                    },
                  ),
                  const SizedBox(height: 12),
                ],
                if (!transfer) ...[
                  TransactionPickerRow(
                    label: 'Category',
                    value: _category.trim().isEmpty
                        ? _defaultCategory
                        : _category.trim(),
                    leadingIcon: categoryIcon(_effectiveCategory),
                    onTap: () => _chooseCategory(app),
                  ),
                  const SizedBox(height: 12),
                ],
                if (transfer && list.length < 2)
                  const Notice(
                    'Add a second account to move money between accounts.',
                    icon: Icons.swap_horiz_rounded,
                  )
                else ...[
                  TransactionPickerRow(
                    label: transfer ? 'From account' : 'Account',
                    value: fromAccount?.name ?? 'Choose account',
                    account: fromAccount,
                    trailingText: fromAccount == null
                        ? null
                        : _accountBalanceText(
                            fromAccount,
                            workspaceTx,
                            app.showBalance,
                          ),
                    onTap: list.isEmpty
                        ? null
                        : () async {
                            final id = await showTransactionAccountSheet(
                              context,
                              accounts: list,
                              transactions: workspaceTx,
                              showBalance: app.showBalance,
                              title: transfer ? 'From account' : 'Account',
                              selectedId: fromId,
                            );
                            if (id != null && mounted) {
                              setState(() {
                                _from = id;
                                if (transfer && _to == id) {
                                  _to = _pick(null, list, not: id);
                                }
                              });
                            }
                          },
                  ),
                  if (transfer) ...[
                    const SizedBox(height: 12),
                    TransactionPickerRow(
                      label: 'To account',
                      value: toAccount?.name ?? 'Choose account',
                      account: toAccount,
                      trailingText: toAccount == null
                          ? null
                          : _accountBalanceText(
                              toAccount,
                              workspaceTx,
                              app.showBalance,
                            ),
                      onTap: list.length < 2
                          ? null
                          : () async {
                              final id = await showTransactionAccountSheet(
                                context,
                                accounts: list,
                                transactions: workspaceTx,
                                showBalance: app.showBalance,
                                title: 'To account',
                                selectedId: toId,
                                excludeId: fromId,
                              );
                              if (id != null && mounted) {
                                setState(() => _to = id);
                              }
                            },
                    ),
                  ],
                ],
                const SizedBox(height: 12),
                if (!shared && !transfer)
                  _pair(
                    TransactionPickerRow(
                      label: 'Amount (₹)',
                      value: amountDisplay,
                      leadingIcon: Icons.currency_rupee_rounded,
                      trailingIcon: Icons.calculate_outlined,
                      onTap: () => _toggleDetails(false),
                    ),
                    TransactionPickerRow(
                      label: 'Currency',
                      value: _foreignAmount?.display ?? 'INR',
                      onTap: _editCurrency,
                    ),
                  )
                else
                  TransactionPickerRow(
                    label: 'Amount (₹)',
                    value: amountDisplay,
                    leadingIcon: Icons.currency_rupee_rounded,
                    trailingIcon: Icons.calculate_outlined,
                    onTap: () => _toggleDetails(false),
                  ),
                const SizedBox(height: 12),
                _pair(
                  TransactionPickerRow(
                    label: 'Date',
                    value: recordDateLabel(_date),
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
          if (_capture case final capture?
              when !transfer && capture.refundOf == null) ...[
            const SizedBox(height: 18),
            const Eyebrow('QUICK LOG'),
            const SizedBox(height: 8),
            KCard(
              borderColor: K.border,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (kind == TransactionKind.expense &&
                      capture.categories.isNotEmpty) ...[
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in capture.categories)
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
                    const SizedBox(height: 8),
                  ],
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Always use for this payee'),
                    value: _always,
                    onChanged: (v) => setState(() => _always = v),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          const Eyebrow('MORE DETAILS'),
          const SizedBox(height: 8),
          KCard(
            borderColor: K.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _title,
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
                                context,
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
                const SizedBox(height: 14),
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
                    category: _category,
                    chosen: _labels,
                    limit: 3,
                  ),
                  onSuggestion: (label) =>
                      setState(() => _labels = [..._labels, label]),
                ),
                const SizedBox(height: 14),
                TransactionStatusField(
                  value: _status,
                  onChanged: (next) => setState(() => _status = next),
                ),
              ],
            ),
          ),
          if (shared) ...[
            const SizedBox(height: 18),
            const Eyebrow('TOGETHER'),
            const SizedBox(height: 8),
            TransactionTogetherCard(
              partnerName: partner,
              showSplitDetails: _entry != EntryKind.income,
              paidByMe: _paidByMe,
              onPaidByChanged: (v) => setState(() => _paidByMe = v),
              yourSharePaise: paise == null
                  ? null
                  : (paise * 5000 + 5000) ~/ 10000,
            ),
          ],
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check_rounded),
            label: Text(
              shared ? 'Save to Together' : 'Save record',
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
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
    _syncPageColor(app, shared);
    // Quick log opens on the details, so one step back closes it.
    final stepBack = _details && _capture == null;
    return PopScope(
      canPop: !stepBack,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && stepBack) _toggleDetails(false);
      },
      child: Scaffold(
        backgroundColor: _details ? K.canvas : _pageColor,
        appBar: AppBar(
          backgroundColor: _barColor,
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
          centerTitle: false,
          titleTextStyle: const TextStyle(
            color: Colors.white,
            fontSize: 20,
            fontWeight: FontWeight.w500,
          ),
          title: Semantics(header: true, child: Text(_heading)),
          leading: IconButton(
            tooltip: stepBack ? 'Back to calculator' : 'Close',
            icon: Icon(
              stepBack ? Icons.arrow_back_rounded : Icons.close_rounded,
            ),
            onPressed: () {
              if (stepBack) {
                _toggleDetails(false);
              } else {
                Navigator.pop(context);
              }
            },
          ),
          actions: [
            IconButton(
              tooltip: 'Save record',
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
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
      ),
    );
  }
}
