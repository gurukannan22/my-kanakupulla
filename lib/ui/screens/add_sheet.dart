import 'dart:math' as math;

import '../../domain/money.dart';
export '../../domain/money.dart' show parseRupees;

import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter/services.dart';

import '../../app_state.dart';
import '../../domain/ledger.dart';
import '../../domain/amount_calculator.dart';
import '../../domain/planner.dart';
import '../bank_logo.dart';
import '../theme.dart';
import '../widgets.dart';
import 'account_detail.dart' show accountTileColor;
import 'create_forms.dart';
import 'planner.dart';

enum _Entry { expense, income, transfer, shared }

Future<void> openTransactionComposer(
  BuildContext context, {
  bool transfer = false,
  PlannerItem? template,
}) => _openEntryForm(
  context,
  transfer ? _Entry.transfer : _Entry.expense,
  template: template,
);

Future<void> _openEntryForm(
  BuildContext context,
  _Entry entry, {
  PlannerItem? template,
}) {
  // A confirmation from the previous screen must not cover the keypad.
  ScaffoldMessenger.maybeOf(context)?.removeCurrentSnackBar();
  return Navigator.of(context).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => _EntryFormScreen(entry: entry, template: template),
    ),
  );
}

Future<PlannerItem?> chooseTransactionTemplate(BuildContext context) {
  final templates = AppScope.of(context).items
      .where((item) => item.type == PlanType.template && item.amount > 0)
      .toList();
  return showModalBottomSheet<PlannerItem>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (context) => SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
        children: [
          ListTile(title: Text('Transaction templates', style: K.h2)),
          if (templates.isEmpty)
            const ListTile(
              subtitle: Text('Create a template in More → Expense templates.'),
            ),
          for (final template in templates)
            ListTile(
              leading: const Icon(Icons.copy_outlined),
              title: Text(template.title),
              onTap: () => Navigator.pop(context, template),
            ),
        ],
      ),
    ),
  );
}

/// "Make a little update": choose what to record, then fill in a short form.
Future<void> showAddSheet(BuildContext context) => showModalBottomSheet<void>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (_) => const _AddSheet(),
);

class _AddSheet extends StatelessWidget {
  const _AddSheet();

  void _then(BuildContext context, Future<void> Function(BuildContext) open) {
    final nav = Navigator.of(context);
    nav.pop();
    open(nav.context);
  }

  void _open(BuildContext context, _Entry entry) {
    final nav = Navigator.of(context);
    nav.pop();
    _openEntryForm(nav.context, entry);
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final tiles = [
      (_Entry.expense, Icons.north_east_rounded, 'Expense', K.peach),
      (_Entry.income, Icons.south_west_rounded, 'Income', K.sage),
      if (!app.together)
        (_Entry.transfer, Icons.swap_horiz_rounded, 'Transfer', K.blue),
      if (app.linked)
        (_Entry.shared, Icons.handshake_outlined, 'Shared expense', K.lilac),
    ];
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Add transaction', style: K.h2),
            if (app.together) ...[
              const SizedBox(height: 4),
              Text('Together', style: K.label),
            ],
            const SizedBox(height: 16),
            KCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (i, (entry, icon, label, tone))
                      in tiles.indexed) ...[
                    if (i > 0) const Divider(),
                    ListTile(
                      leading: IconSquare(icon, tone: tone, size: 36),
                      title: Text(label, style: K.bodyStrong),
                      trailing: const Icon(
                        Icons.chevron_right_rounded,
                        size: 20,
                      ),
                      onTap: () => _open(context, entry),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              children: [
                TextButton.icon(
                  icon: const Icon(Icons.copy_outlined, size: 18),
                  label: const Text('Templates'),
                  onPressed: () => _then(
                    context,
                    (context) => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => const PlannerScreen(PlanType.template),
                      ),
                    ),
                  ),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.account_balance_outlined, size: 18),
                  label: const Text('Add account'),
                  onPressed: () => _then(context, openAddAccount),
                ),
                TextButton.icon(
                  icon: const Icon(Icons.flag_outlined, size: 18),
                  label: const Text('Create goal'),
                  onPressed: () => _then(context, openAddGoal),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _EntryFormScreen extends StatefulWidget {
  const _EntryFormScreen({required this.entry, this.template});
  final PlannerItem? template;
  final _Entry entry;
  @override
  State<_EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends State<_EntryFormScreen> {
  final _title = TextEditingController();
  final _calculator = AmountCalculator();
  bool _details = false;
  ForeignAmount? _foreignAmount;
  late _Entry _entry = widget.entry;
  String _labels = '';
  bool _paidByMe = true;
  String? _from;
  String? _to;
  String _category = '';
  DateTime _date = DateTime.now();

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
  }

  void _applyTemplate(PlannerItem template) {
    _entry = _entry == _Entry.shared ? _Entry.shared : _Entry.expense;
    _title.text = template.title;
    _category = template.note;
    _from = template.account.isEmpty ? null : template.account;
    _foreignAmount = null;
    _calculator.setAmount(template.amount);
  }

  Future<void> _pickTemplate() async {
    final template = await chooseTransactionTemplate(context);
    if (mounted && template != null) setState(() => _applyTemplate(template));
  }

  @override
  void dispose() {
    _title.dispose();
    super.dispose();
  }

  String get _heading => switch (_entry) {
    _Entry.expense => 'New expense',
    _Entry.income => 'New income',
    _Entry.transfer => 'New transfer',
    _Entry.shared => 'New shared expense',
  };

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
    final app = AppScope.of(context);
    final shared =
        _entry == _Entry.shared || (app.together && _entry != _Entry.transfer);
    final kind = switch (_entry) {
      _Entry.income => TransactionKind.income,
      _Entry.transfer => TransactionKind.transfer,
      _ => TransactionKind.expense,
    };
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
    final postings = switch (kind) {
      TransactionKind.income => [
        Posting(account, paise),
        Posting('income', -paise),
      ],
      TransactionKind.transfer => [
        Posting(account, -paise),
        Posting(to!, paise),
      ],
      TransactionKind.expense => [
        Posting(account, -paise),
        Posting('expense', paise),
      ],
    };
    app.addTransaction(
      LedgerTransaction(
        id: 'u${DateTime.now().microsecondsSinceEpoch}',
        workspaceId: shared ? 'together' : 'me',
        title: _title.text.trim().isNotEmpty
            ? _title.text.trim()
            : _category.trim().isNotEmpty && kind != TransactionKind.transfer
            ? _category.trim()
            : kindLabel(kind),
        date: _date,
        kind: kind,
        labels: _labels
            .split(',')
            .map((label) => label.trim())
            .where((label) => label.isNotEmpty)
            .toSet()
            .toList(),
        foreignAmount: !shared && _entry != _Entry.transfer
            ? _foreignAmount
            : null,
        category:
            kind != TransactionKind.transfer && _category.trim().isNotEmpty
            ? _category.trim()
            : switch (kind) {
                TransactionKind.income => 'Income',
                TransactionKind.transfer => 'Transfer',
                TransactionKind.expense => 'Other',
              },
        accountLabel: switch (kind) {
          TransactionKind.transfer => '${name(account)} → ${name(to)}',
          _ => name(account),
        },
        status: RecordStatus.verified,
        visibility: shared ? Visibility.shared : Visibility.private,
        split: shared && kind == TransactionKind.expense
            ? Split(paidByMe: _paidByMe)
            : null,
        postings: postings,
      ),
    );
    HapticFeedback.mediumImpact();
    FocusManager.instance.primaryFocus?.unfocus();
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger.showSnackBar(
      SnackBar(
        content: Text(shared ? 'Saved to Together.' : 'Transaction saved.'),
      ),
    );
  }

  Future<void> _editCurrency() async {
    FocusManager.instance.primaryFocus?.unfocus();
    final original = _foreignAmount;
    var code = original?.currency.code ?? 'INR';
    var amount = original?.display.split(' ').last ?? '';
    final form = GlobalKey<FormState>();
    final result = await showDialog<({ForeignAmount? amount})>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          final currency = ForeignCurrency.values
              .where((item) => item.code == code)
              .firstOrNull;
          return AlertDialog(
            title: const Text('Transaction currency'),
            scrollable: true,
            content: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  DropdownButtonFormField<String>(
                    initialValue: code,
                    isExpanded: true,
                    decoration: const InputDecoration(labelText: 'Currency'),
                    items: [
                      const DropdownMenuItem(value: 'INR', child: Text('INR')),
                      for (final item in ForeignCurrency.values)
                        DropdownMenuItem(
                          value: item.code,
                          child: Text(item.code),
                        ),
                    ],
                    onChanged: (value) {
                      if (value == null || value == code) return;
                      setDialogState(() {
                        code = value;
                        amount = original?.currency.code == code
                            ? original!.display.split(' ').last
                            : '';
                      });
                    },
                  ),
                  if (currency != null) ...[
                    const SizedBox(height: 12),
                    TextFormField(
                      key: ValueKey(currency),
                      initialValue: amount,
                      decoration: InputDecoration(
                        labelText: 'Original amount (${currency.code})',
                        helperText: 'Use the calculator for the INR amount charged or received.',
                        helperMaxLines: 3,
                      ),
                      keyboardType: TextInputType.numberWithOptions(
                        decimal: currency.digits != 0,
                      ),
                      onChanged: (value) => amount = value,
                      validator: (value) =>
                          ForeignAmount.parse(currency, value ?? '') == null
                          ? 'Enter a valid amount'
                          : null,
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  if (!form.currentState!.validate()) return;
                  Navigator.pop(context, (
                    amount: currency == null
                        ? null
                        : ForeignAmount.parse(currency, amount),
                  ));
                },
                child: const Text('Apply currency'),
              ),
            ],
          );
        },
      ),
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

  Future<String?> _chooseAccount(
    List<LedgerAccount> list,
    String title, {
    String? not,
  }) => showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (context) => SafeArea(
      top: false,
      child: ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          ListTile(title: Text(title, style: K.h2)),
          for (final (i, a) in list.indexed)
            if (a.id != not)
              ListTile(
                leading: switch (a.bankDetails?.bankName) {
                  final bank? => BankLogo(bank, size: 36, radius: 18),
                  null => CircleAvatar(
                    radius: 18,
                    backgroundColor: accountTileColor(a, i),
                    child: Icon(
                      accountIcon(a.icon),
                      size: 18,
                      color: Colors.white,
                    ),
                  ),
                },
                title: Text(a.name),
                onTap: () => Navigator.pop(context, a.id),
              ),
        ],
      ),
    ),
  );

  Future<void> _chooseCategory(AppController app) async {
    final used = <String>{
      for (final t in app.transactions)
        if (t.category.trim().isNotEmpty) t.category.trim(),
    }.take(12).toList();
    final picked = await showDialog<String>(
      context: context,
      builder: (context) => _CategoryDialog(initial: _category, used: used),
    );
    if (picked != null && mounted) setState(() => _category = picked.trim());
  }

  Color get _barColor => Color.lerp(_pageColor, Colors.black, .2)!;

  Widget _picker(String label, String value, VoidCallback? onTap) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
      child: Column(
        children: [
          Text(
            label,
            style: TextStyle(
              color: Colors.white.withValues(alpha: .6),
              fontSize: 12,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value.toUpperCase(),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 14,
              fontWeight: FontWeight.w500,
              letterSpacing: .3,
            ),
          ),
        ],
      ),
    ),
  );

  Widget _amountPanel(AppController app, bool shared) {
    final options = {
      _Entry.income: 'INCOME',
      _Entry.expense: 'EXPENSE',
      if (!app.together) _Entry.transfer: 'TRANSFER',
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
            _Entry.expense || _Entry.shared => '−',
            _Entry.income => '+',
            _Entry.transfer => '',
          };
    final list = _accounts(app, shared);
    final transfer = _entry == _Entry.transfer;
    final from = _pick(_from, list);
    final to = _pick(_to, list, not: from);
    String nameOf(String? id) =>
        list.where((a) => a.id == id).firstOrNull?.name ?? 'Choose';
    const white70 = Color(0xb3ffffff);
    final keypadHeight = (MediaQuery.sizeOf(context).height * .42).clamp(
      250.0,
      380.0,
    );
    return LayoutBuilder(
      builder: (context, box) {
        // Leave room for the tabs, templates bar and amount when the screen is
        // short (small phone, large text, or a keyboard is open); drop the
        // keypad entirely rather than overflow.
        final room = box.maxHeight - 44 - (transfer ? 0 : 40) - 96;
        final keypad = room >= 160 ? math.min(keypadHeight, room) : 0.0;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_entry != _Entry.shared)
              SizedBox(
                height: 44,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final (i, o) in options.entries.indexed) ...[
                      if (i > 0)
                        Container(
                          width: 1,
                          margin: const EdgeInsets.symmetric(vertical: 10),
                          color: Colors.white.withValues(alpha: .25),
                        ),
                      Expanded(
                        child: Semantics(
                          button: true,
                          selected: o.key == _entry,
                          child: Material(
                            color: o.key == _entry
                                ? _barColor
                                : Colors.transparent,
                            child: InkWell(
                              onTap: () => setState(() {
                                if (_entry == o.key) return;
                                _entry = o.key;
                                _category = '';
                                _foreignAmount = null;
                              }),
                              child: Center(
                                child: Text(
                                  o.value,
                                  style: TextStyle(
                                    color: o.key == _entry
                                        ? Colors.white
                                        : white70,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    letterSpacing: .6,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            Expanded(
              child: Stack(
                children: [
                  Positioned.fill(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(16, 4, 40, 8),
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
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 34,
                                    fontWeight: FontWeight.w200,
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
                                    style: TextStyle(
                                      color: Colors.white,
                                      fontSize: 64,
                                      fontWeight: FontWeight.w200,
                                      height: 1.15,
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 6),
                              if (!shared && !transfer)
                                TextButton(
                                  style: TextButton.styleFrom(
                                    foregroundColor: Colors.white,
                                    minimumSize: const Size(48, 48),
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                  ),
                                  onPressed: _editCurrency,
                                  child: Tooltip(
                                    message: 'Choose currency',
                                    child: Text(
                                      _foreignAmount?.display ?? 'INR',
                                      style: const TextStyle(
                                        fontSize: 22,
                                        fontWeight: FontWeight.w200,
                                      ),
                                    ),
                                  ),
                                )
                              else
                                const Text(
                                  'INR',
                                  style: TextStyle(
                                    color: Colors.white,
                                    fontSize: 22,
                                    fontWeight: FontWeight.w200,
                                  ),
                                ),
                            ],
                          ),
                          if (_foreignAmount != null)
                            const Text(
                              'Statement amount in INR',
                              textAlign: TextAlign.right,
                              style: TextStyle(color: white70, fontSize: 12),
                            ),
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
                          const SizedBox(height: 16),
                          if (transfer && list.length < 2)
                            const Notice(
                              'Add a second account to move money between accounts.',
                              icon: Icons.swap_horiz_rounded,
                            )
                          else
                            Row(
                              children: [
                                Expanded(
                                  child: _picker(
                                    transfer ? 'From account' : 'Account',
                                    nameOf(from),
                                    () async {
                                      final id = await _chooseAccount(
                                        list,
                                        'Account',
                                      );
                                      if (id != null && mounted) {
                                        setState(() => _from = id);
                                      }
                                    },
                                  ),
                                ),
                                Expanded(
                                  child: transfer
                                      ? _picker(
                                          'To account',
                                          nameOf(to),
                                          () async {
                                            final id = await _chooseAccount(
                                              list,
                                              'To account',
                                              not: from,
                                            );
                                            if (id != null && mounted) {
                                              setState(() => _to = id);
                                            }
                                          },
                                        )
                                      : _picker(
                                          'Category',
                                          _category.isEmpty
                                              ? 'Choose'
                                              : _category,
                                          () => _chooseCategory(app),
                                        ),
                                ),
                              ],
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
                      message: 'More transaction details',
                      child: Semantics(
                        button: true,
                        label: 'More transaction details',
                        excludeSemantics: true,
                        child: Material(
                          color: Colors.white,
                          borderRadius: const BorderRadius.horizontal(
                            left: Radius.circular(24),
                          ),
                          child: InkWell(
                            borderRadius: const BorderRadius.horizontal(
                              left: Radius.circular(24),
                            ),
                            onTap: () => _toggleDetails(true),
                            child: SizedBox(
                              width: 30,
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
            if (!transfer)
              Material(
                color: Color.lerp(_pageColor, Colors.white, .14),
                child: InkWell(
                  onTap: _pickTemplate,
                  child: const SizedBox(
                    height: 40,
                    child: Center(
                      child: Text(
                        'TEMPLATES',
                        style: TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: .8,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            if (keypad > 0)
              SizedBox(
                height: keypad,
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
                    Expanded(
                      flex: 2,
                      child: ColoredBox(
                        color: K.pick(
                          const Color(0xff141414),
                          const Color(0xffdcdfe3),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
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
      child: InkWell(
        onTap: press,
        onLongPress: clear ? () => press('AC') : null,
        child: Center(
          child: clear
              ? Icon(Icons.backspace_outlined, color: keyColor, size: 22)
              : Text(
                  key == '×' ? '*' : key,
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

  static TextStyle get _detailValue => TextStyle(color: K.text, fontSize: 18);

  InputDecoration _bare(String hint) => InputDecoration(
    hintText: hint,
    hintStyle: TextStyle(color: K.faint, fontSize: 18),
    filled: false,
    isDense: true,
    contentPadding: const EdgeInsets.symmetric(vertical: 8),
    border: InputBorder.none,
    enabledBorder: InputBorder.none,
    focusedBorder: InputBorder.none,
  );

  Widget _dropdownValue(String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 8),
    child: Row(
      children: [
        Expanded(child: Text(value, style: _detailValue)),
        Icon(Icons.arrow_drop_down_rounded, color: K.muted, size: 28),
      ],
    ),
  );

  /// One row of the details page: small grey label over the value, with a
  /// hairline under it.
  Widget _detailRow(String label, Widget child, {VoidCallback? onTap}) {
    final body = Container(
      padding: const EdgeInsets.fromLTRB(0, 18, 0, 8),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: K.outline)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(label, style: TextStyle(color: K.muted, fontSize: 13)),
          const SizedBox(height: 4),
          child,
        ],
      ),
    );
    if (onTap == null) return body;
    return Semantics(
      button: true,
      child: InkWell(onTap: onTap, child: body),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final shared =
        _entry == _Entry.shared || (app.together && _entry != _Entry.transfer);
    final partner = app.link.partnerName ?? 'Partner';
    _syncPageColor(app, shared);
    return PopScope(
      canPop: !_details,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _details) _toggleDetails(false);
      },
      child: Scaffold(
        backgroundColor: _details ? K.surface : _pageColor,
        appBar: AppBar(
          backgroundColor: _barColor,
          foregroundColor: Colors.white,
          iconTheme: const IconThemeData(color: Colors.white),
          centerTitle: true,
          titleTextStyle: const TextStyle(
            color: Colors.white,
            fontSize: 22,
            fontWeight: FontWeight.w400,
          ),
          title: _details
              ? Text(
                  _calculator.amountPaise == null
                      ? '₹0'
                      : money(_calculator.amountPaise!),
                )
              : Semantics(
                  header: true,
                  label: _heading,
                  child: const SizedBox(),
                ),
          leading: IconButton(
            tooltip: _details ? 'Back to calculator' : 'Close',
            icon: Icon(
              _details ? Icons.arrow_back_rounded : Icons.close_rounded,
            ),
            onPressed: () {
              if (_details) {
                _toggleDetails(false);
              } else {
                Navigator.pop(context);
              }
            },
          ),
          actions: [
            IconButton(
              tooltip: 'Save transaction',
              onPressed: _save,
              icon: const Icon(Icons.check_rounded),
            ),
          ],
        ),
        body: SafeArea(
          top: false,
          child: IndexedStack(
            index: _details ? 1 : 0,
            sizing: StackFit.expand,
            children: [
              _amountPanel(app, shared),
              ColoredBox(
                color: K.surface,
                child: ListView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(13, 8, 13, 24),
                  children: [
                    if (shared)
                      _detailRow(
                        'Together',
                        Text('Shared with $partner', style: _detailValue),
                      ),
                    _detailRow(
                      'Note',
                      TextField(
                        controller: _title,
                        textCapitalization: TextCapitalization.sentences,
                        style: _detailValue,
                        decoration: _bare('Description'),
                      ),
                    ),
                    _detailRow(
                      'Labels',
                      TextField(
                        style: _detailValue,
                        decoration: _bare('Separate labels with commas'),
                        onChanged: (value) => _labels = value,
                      ),
                    ),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _detailRow(
                            'Date',
                            _dropdownValue('${dayMonth(_date)} ${_date.year}'),
                            onTap: () async {
                              final d = await showDatePicker(
                                context: context,
                                initialDate: _date,
                                firstDate: DateTime(2000),
                                lastDate: DateTime(2100),
                              );
                              if (d == null || !mounted) return;
                              setState(
                                () => _date = DateTime(
                                  d.year,
                                  d.month,
                                  d.day,
                                  _date.hour,
                                  _date.minute,
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(width: 20),
                        Expanded(
                          child: _detailRow(
                            'Time',
                            _dropdownValue(
                              TimeOfDay.fromDateTime(_date).format(context),
                            ),
                            onTap: () async {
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
                            },
                          ),
                        ),
                      ],
                    ),
                    if (!shared && _entry != _Entry.transfer)
                      _detailRow(
                        'Currency',
                        _dropdownValue(_foreignAmount?.display ?? 'INR'),
                        onTap: _editCurrency,
                      ),
                    if (shared && _entry != _Entry.income)
                      _detailRow(
                        'Paid by',
                        Padding(
                          padding: const EdgeInsets.only(top: 4),
                          child: Segmented<bool>(
                            options: {true: 'You', false: partner},
                            value: _paidByMe,
                            onChanged: (v) => setState(() => _paidByMe = v),
                          ),
                        ),
                      ),
                    if (shared)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text('Split 50 / 50', style: K.small),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Owns its text controller so it is disposed only after the dialog's exit
/// animation finishes, not while the closing TextField still listens to it.
class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({required this.initial, required this.used});
  final String initial;
  final List<String> used;
  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Category'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          autofocus: widget.used.isEmpty,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Category name'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        if (widget.used.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in widget.used)
                ActionChip(
                  label: Text(c),
                  onPressed: () => Navigator.pop(context, c),
                ),
            ],
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: const Text('Done'),
      ),
    ],
  );
}
