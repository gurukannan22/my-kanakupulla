import '../date_fields.dart';
import '../../domain/money.dart';
export '../../domain/money.dart' show parseRupees;

import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter/services.dart';

import '../../app_state.dart';
import '../../domain/ledger.dart';
import '../../domain/amount_calculator.dart';
import '../../domain/planner.dart';
import '../theme.dart';
import '../widgets.dart';
import 'create_forms.dart';
import 'planner.dart';

enum _Entry { expense, income, transfer, shared }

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
    nav.push(
      MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => _EntryFormScreen(entry: entry),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final tiles = [
      (_Entry.expense, Icons.south_west_rounded, 'Expense', K.peach),
      (_Entry.income, Icons.north_east_rounded, 'Income', K.sage),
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
            const SizedBox(height: 4),
            Text(app.together ? 'Together' : 'Personal', style: K.label),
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
  const _EntryFormScreen({required this.entry});
  final _Entry entry;
  @override
  State<_EntryFormScreen> createState() => _EntryFormScreenState();
}

class _EntryFormScreenState extends State<_EntryFormScreen> {
  final _form = GlobalKey<FormState>();
  final _title = TextEditingController();
  final _calculator = AmountCalculator();
  bool _details = false;
  final _foreignAmount = TextEditingController();
  ForeignCurrency? _currency;
  bool _showCurrency = false;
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
  void dispose() {
    _title.dispose();
    _foreignAmount.dispose();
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
    final invalid = _form.currentState!.validateGranularly().firstOrNull;
    if (invalid != null) {
      _toggleDetails(true);
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && invalid.mounted) {
          Scrollable.ensureVisible(invalid.context, alignment: .2);
        }
      });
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
        foreignAmount: !shared && _entry != _Entry.transfer && _currency != null
            ? ForeignAmount.parse(_currency!, _foreignAmount.text)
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
        content: Text(
          shared ? 'Saved to Together.' : 'Saved. Only you can see this.',
        ),
      ),
    );
  }

  List<Widget> _accountFields(AppController app, bool shared) {
    final list = _accounts(app, shared);
    final transfer = _entry == _Entry.transfer;
    final from = _pick(_from, list);
    final to = _pick(_to, list, not: from);
    DropdownButtonFormField<String> field(
      String label,
      String? value,
      ValueChanged<String?> onChanged, {
      String? not,
    }) => DropdownButtonFormField<String>(
      initialValue: value,
      key: ValueKey('$label-$value'),
      isExpanded: true,
      decoration: InputDecoration(labelText: label),
      items: [
        for (final a in list)
          if (a.id != not)
            DropdownMenuItem(
              value: a.id,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(accountIcon(a.icon), size: 18, color: K.muted),
                  const SizedBox(width: 10),
                  Flexible(
                    child: Text(a.name, overflow: TextOverflow.ellipsis),
                  ),
                ],
              ),
            ),
      ],
      onChanged: (v) => setState(() => onChanged(v)),
    );
    return [
      const SizedBox(height: 14),
      if (!transfer)
        field(
          _entry == _Entry.income ? 'Received into' : 'Paid from',
          from,
          (v) => _from = v,
        )
      else if (list.length < 2)
        const Notice(
          'Add a second account to move money between accounts.',
          icon: Icons.swap_horiz_rounded,
        )
      else ...[
        field('From', from, (v) => _from = v),
        const SizedBox(height: 14),
        field('To', to, (v) => _to = v, not: from),
        const SizedBox(height: 10),
        Text(
          'Transfers move money between your accounts and never count as '
          'spending.',
          style: K.small,
        ),
      ],
    ];
  }

  void _toggleDetails(bool show) {
    if (_details == show) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _details = show);
  }

  Widget _amountPanel(AppController app, bool shared) {
    final options = {
      _Entry.expense: 'Expense',
      _Entry.income: 'Income',
      if (!app.together) _Entry.transfer: 'Transfer',
    };
    final raw = _calculator.input;
    final parts = raw.split('.');
    final amount = raw.isEmpty
        ? '0'
        : '${parts.first.startsWith('-') ? '−' : ''}'
              '${groupIndianDigits(parts.first.replaceFirst('-', ''))}'
              '${parts.length == 2 ? '.${parts.last}' : ''}';
    final sign = raw.startsWith('-')
        ? ''
        : switch (_entry) {
            _Entry.expense || _Entry.shared => '−',
            _Entry.income => '+',
            _Entry.transfer => '',
          };
    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 4, 20, 16),
      children: [
        if (_entry != _Entry.shared)
          Segmented<_Entry>(
            options: options,
            value: _entry,
            onChanged: (entry) => setState(() {
              if (_entry == entry) return;
              _entry = entry;
              _category = '';
              _currency = null;
              _showCurrency = false;
              _foreignAmount.clear();
            }),
          ),
        const SizedBox(height: 12),
        KCard(
          color: K.sage.bg,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          _calculator.pending == null
                              ? 'Amount · INR'
                              : 'Amount · ${_calculator.pending}',
                          style: K.label,
                        ),
                        const SizedBox(height: 6),
                        FittedBox(
                          alignment: Alignment.centerLeft,
                          fit: BoxFit.scaleDown,
                          child: Text(
                            '$sign₹$amount',
                            style: K.h1.copyWith(fontSize: 44),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Tooltip(
                    message: 'More transaction details',
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(16),
                      child: IconButton(
                        icon: const Icon(Icons.chevron_left_rounded),
                        onPressed: () => _toggleDetails(true),
                      ),
                    ),
                  ),
                ],
              ),
              if (_calculator.error case final error?) ...[
                const SizedBox(height: 6),
                Text(error, style: K.label.copyWith(color: K.destructive)),
              ],
              ..._accountFields(app, shared),
              if (_entry != _Entry.transfer) ...[
                const SizedBox(height: 12),
                TextFormField(
                  key: ValueKey('category-$_entry'),
                  initialValue: _category,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Category (optional)',
                  ),
                  onChanged: (value) => _category = value,
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),
        for (final row in const [
          ['7', '8', '9', '÷'],
          ['4', '5', '6', '×'],
          ['1', '2', '3', '−'],
          ['.', '0', '⌫', '+'],
          ['AC', '='],
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Row(
              children: [
                for (final (index, key) in row.indexed) ...[
                  if (index > 0) const SizedBox(width: 6),
                  Expanded(child: _key(key)),
                ],
              ],
            ),
          ),
      ],
    );
  }

  Widget _key(String key) {
    final primary = key == '=';
    final label = switch (key) {
      '⌫' => 'Delete digit',
      'AC' => 'Clear calculator',
      '=' => 'Calculate',
      _ => key,
    };
    void press() {
      HapticFeedback.selectionClick();
      setState(() => _calculator.press(key));
    }

    return Semantics(
      button: true,
      label: label,
      onTap: press,
      excludeSemantics: true,
      child: Material(
        color: primary ? K.button : K.surface,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: press,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Center(
              child: Text(
                key,
                style: K.h2.copyWith(color: primary ? Colors.white : K.text),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final shared =
        _entry == _Entry.shared || (app.together && _entry != _Entry.transfer);
    final partner = app.link.partnerName ?? 'Partner';
    return PopScope(
      canPop: !_details,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _details) _toggleDetails(false);
      },
      child: Scaffold(
        appBar: AppBar(
          title: Text(_details ? 'Transaction details' : _heading),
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
              Form(
                key: _form,
                child: SingleChildScrollView(
                  keyboardDismissBehavior:
                      ScrollViewKeyboardDismissBehavior.onDrag,
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_calculator.amountPaise case final amount?) ...[
                        Text(money(amount, showPaise: true), style: K.metric),
                        const SizedBox(height: 8),
                      ],
                      Text(
                        shared
                            ? 'Together · Visible to you and $partner'
                            : 'Personal · Private to you',
                        style: K.label,
                      ),
                      const SizedBox(height: 16),
                      if (_showCurrency &&
                          !shared &&
                          _entry != _Entry.transfer) ...[
                        DropdownButtonFormField<String>(
                          initialValue: _currency?.code ?? 'INR',
                          decoration: const InputDecoration(
                            labelText: 'Currency',
                          ),
                          items: [
                            const DropdownMenuItem(
                              value: 'INR',
                              child: Text('INR'),
                            ),
                            for (final currency in ForeignCurrency.values)
                              DropdownMenuItem(
                                value: currency.code,
                                child: Text(currency.code),
                              ),
                          ],
                          onChanged: (code) => setState(() {
                            _currency = ForeignCurrency.values
                                .where((c) => c.code == code)
                                .firstOrNull;
                          }),
                        ),
                        const SizedBox(height: 14),
                        if (_currency case final currency?) ...[
                          TextFormField(
                            controller: _foreignAmount,
                            keyboardType: TextInputType.numberWithOptions(
                              decimal: currency.digits != 0,
                            ),
                            decoration: InputDecoration(
                              labelText: 'Original amount (${currency.code})',
                            ),
                            validator: (value) =>
                                ForeignAmount.parse(currency, value ?? '') ==
                                    null
                                ? 'Enter a valid ${currency.code} amount'
                                : null,
                          ),
                          const SizedBox(height: 14),
                        ],
                      ],
                      TextFormField(
                        controller: _title,
                        textCapitalization: TextCapitalization.sentences,
                        decoration: const InputDecoration(
                          labelText: 'Description (optional)',
                        ),
                      ),
                      const SizedBox(height: 14),
                      if (!_showCurrency &&
                          !shared &&
                          _entry != _Entry.transfer)
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () =>
                                setState(() => _showCurrency = true),
                            child: const Text('Use another currency'),
                          ),
                        ),
                      const SizedBox(height: 14),
                      CalendarDateField(
                        label: 'Transaction date',
                        value: _date,
                        onSelected: (d) => setState(
                          () => _date = DateTime(
                            d.year,
                            d.month,
                            d.day,
                            _date.hour,
                            _date.minute,
                          ),
                        ),
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        decoration: const InputDecoration(
                          labelText: 'Labels',
                          hintText: 'Separate labels with commas',
                        ),
                        onChanged: (value) => _labels = value,
                      ),
                      const SizedBox(height: 8),
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Time'),
                        subtitle: Text(
                          TimeOfDay.fromDateTime(_date).format(context),
                        ),
                        trailing: const Icon(Icons.schedule_outlined),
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
                      if (shared && _entry != _Entry.income) ...[
                        const SizedBox(height: 20),
                        Text('Paid by', style: K.label),
                        const SizedBox(height: 8),
                        Segmented<bool>(
                          options: {true: 'You', false: partner},
                          value: _paidByMe,
                          onChanged: (v) => setState(() => _paidByMe = v),
                        ),
                        const SizedBox(height: 10),
                        Text('Split 50 / 50', style: K.small),
                      ],

                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: _save,
                        child: const Text('Save transaction'),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
