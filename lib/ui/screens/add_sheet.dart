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

Future<void> openTransactionComposer(
  BuildContext context, {
  bool transfer = false,
  PlannerItem? template,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute<void>(
    fullscreenDialog: true,
    builder: (_) => _EntryFormScreen(
      entry: transfer ? _Entry.transfer : _Entry.expense,
      template: template,
    ),
  ),
);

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
  int _templateRevision = 0;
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
    _templateRevision++;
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
    final tone = switch (_entry) {
      _Entry.income => K.sage,
      _Entry.transfer => K.blue,
      _Entry.expense || _Entry.shared => K.lilac,
    };
    return CustomScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      slivers: [
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
          sliver: SliverList.list(
            children: [
              if (_entry != _Entry.shared)
                Segmented<_Entry>(
                  options: options,
                  value: _entry,
                  onChanged: (entry) => setState(() {
                    if (_entry == entry) return;
                    _entry = entry;
                    _category = '';
                    _foreignAmount = null;
                  }),
                ),
              const SizedBox(height: 12),
              KCard(
                color: tone.bg,
                borderColor: tone.bg,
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
                                    ? (_foreignAmount == null
                                          ? 'Amount · INR'
                                          : 'Statement amount · INR')
                                    : 'Amount · ${_calculator.pending}',
                                style: K.label,
                              ),
                              const SizedBox(height: 6),
                              FittedBox(
                                alignment: Alignment.centerLeft,
                                fit: BoxFit.scaleDown,
                                child: Text(
                                  '$sign₹$amount',
                                  style: K.h1.copyWith(
                                    fontSize: 44,
                                    color: tone.fg,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Tooltip(
                          message: 'More transaction details',
                          child: FilledButton.tonalIcon(
                            style: FilledButton.styleFrom(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              foregroundColor: K.button,
                              backgroundColor: K.surface,
                            ),
                            icon: const Icon(Icons.tune_rounded, size: 18),
                            label: const Text('Details'),
                            onPressed: () => _toggleDetails(true),
                          ),
                        ),
                      ],
                    ),
                    if (!shared && _entry != _Entry.transfer)
                      Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: _editCurrency,
                          icon: const Icon(
                            Icons.currency_exchange_rounded,
                            size: 18,
                          ),
                          label: Text(
                            _foreignAmount?.display ?? 'Choose currency',
                          ),
                        ),
                      ),
                    if (_calculator.error case final error?) ...[
                      const SizedBox(height: 6),
                      Text(
                        error,
                        style: K.label.copyWith(color: K.destructive),
                      ),
                    ],
                    ..._accountFields(app, shared),
                    if (_entry != _Entry.transfer) ...[
                      const SizedBox(height: 12),
                      TextFormField(
                        key: ValueKey(('category', _entry, _templateRevision)),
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
            ],
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          sliver: SliverFillRemaining(
            hasScrollBody: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                const SizedBox(height: 12),
                if (_entry != _Entry.transfer)
                  OutlinedButton.icon(
                    onPressed: _pickTemplate,
                    icon: const Icon(Icons.copy_outlined, size: 18),
                    label: const Text('Templates'),
                  ),
                if (_entry != _Entry.transfer) const SizedBox(height: 6),
                KCard(
                  color: K.hover,
                  borderColor: K.hover,
                  padding: const EdgeInsets.all(8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          children: [
                            for (final row in const [
                              ['7', '8', '9'],
                              ['4', '5', '6'],
                              ['1', '2', '3'],
                              ['.', '0', '⌫'],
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
                            SizedBox(width: double.infinity, child: _key('AC')),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          children: [
                            for (final key in const [
                              '÷',
                              '×',
                              '−',
                              '+',
                              '=',
                            ]) ...[
                              _key(key),
                              if (key != '=') const SizedBox(height: 6),
                            ],
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _key(String key) {
    final primary = key == '=';
    final operation = const ['÷', '×', '−', '+'].contains(key);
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
        color: primary
            ? K.button
            : operation
            ? K.blue.bg
            : K.surface,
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
              SingleChildScrollView(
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
                    if (shared) ...[
                      Text('Together', style: K.label),
                      const SizedBox(height: 12),
                    ],
                    TextFormField(
                      controller: _title,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (!shared && _entry != _Entry.transfer)
                      ListTile(
                        contentPadding: EdgeInsets.zero,
                        title: const Text('Currency'),
                        subtitle: Text(_foreignAmount?.display ?? 'INR'),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: _editCurrency,
                      ),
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
            ],
          ),
        ),
      ),
    );
  }
}
