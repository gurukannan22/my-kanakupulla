import '../../domain/money.dart';
export '../../domain/money.dart' show parseRupees;

import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter/services.dart';

import '../../app_state.dart';
import '../../domain/ledger.dart';
import '../theme.dart';
import '../widgets.dart';
import 'create_forms.dart';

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
    final stack =
        MediaQuery.sizeOf(context).width < 350 ||
        MediaQuery.textScalerOf(context).scale(14) > 19;
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 0, 22, 18),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('Make a little update', style: K.h2),
            const SizedBox(height: 4),
            Text(
              'Current workspace: ${app.together ? 'Together' : 'Personal'}'
              '${app.linked ? ' · Sharing is always your choice' : ''}',
              style: K.small,
            ),
            const SizedBox(height: 18),
            LayoutBuilder(
              builder: (context, constraints) {
                const gap = 10.0;
                final width = stack
                    ? constraints.maxWidth
                    : (constraints.maxWidth - gap) / 2;
                Widget tile(
                  IconData icon,
                  String label,
                  Tone tone,
                  VoidCallback action,
                ) => SizedBox(
                  width: width,
                  child: _Tile(
                    icon: icon,
                    label: label,
                    tone: tone,
                    onTap: action,
                  ),
                );
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: [
                    for (final (entry, icon, label, tone) in tiles)
                      tile(icon, label, tone, () => _open(context, entry)),
                    tile(
                      Icons.account_balance_outlined,
                      'Account',
                      K.sand,
                      () => _then(context, openAddAccount),
                    ),
                    tile(
                      Icons.flag_outlined,
                      'Goal',
                      K.sage,
                      () => _then(context, openAddGoal),
                    ),
                  ],
                );
              },
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                const Icon(Icons.lock_outline, size: 15, color: K.muted),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'New personal records are private by default.',
                    style: K.small,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile({
    required this.icon,
    required this.label,
    required this.tone,
    required this.onTap,
  });
  final IconData icon;
  final String label;
  final Tone tone;
  final VoidCallback onTap;
  @override
  Widget build(BuildContext context) => KCard(
    onTap: onTap,
    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
    radius: 12,
    child: Row(
      children: [
        IconSquare(icon, tone: tone, size: 34, radius: 9),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            label,
            style: K.bodyStrong,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    ),
  );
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
  final _amount = TextEditingController();
  final _foreignAmount = TextEditingController();
  ForeignCurrency? _currency;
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
    _amount.dispose();
    _foreignAmount.dispose();
    super.dispose();
  }

  String get _heading => switch (widget.entry) {
    _Entry.expense => 'New expense',
    _Entry.income => 'New income',
    _Entry.transfer => 'New transfer',
    _Entry.shared => 'New shared expense',
  };

  void _save() {
    if (!_form.currentState!.validate()) return;
    final app = AppScope.of(context);
    final paise = parseRupees(_amount.text)!;
    final shared =
        widget.entry == _Entry.shared ||
        (app.together && widget.entry != _Entry.transfer);
    final kind = switch (widget.entry) {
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
        title: _title.text.trim(),
        date: _date,
        kind: kind,
        foreignAmount: !shared && _currency != null
            ? ForeignAmount.parse(_currency!, _foreignAmount.text)
            : null,
        category: _category.trim().isNotEmpty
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
    final transfer = widget.entry == _Entry.transfer;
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
          widget.entry == _Entry.income ? 'Received into' : 'Paid from',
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

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final shared =
        widget.entry == _Entry.shared ||
        (app.together && widget.entry != _Entry.transfer);
    final partner = app.link.partnerName ?? 'Partner';
    return Scaffold(
      appBar: AppBar(
        backgroundColor: K.canvas,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close_rounded),
          onPressed: () => Navigator.pop(context),
        ),
      ),
      body: Form(
        key: _form,
        child: ListView(
          keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
          padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
          children: [
            PageHeading(
              eyebrow: shared ? 'Together' : 'Personal',
              title: '$_heading.',
              subtitle: shared
                  ? 'Visible to you and $partner.'
                  : 'Private to you. Nothing is shared.',
            ),
            const SizedBox(height: 22),
            TextFormField(
              controller: _title,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(labelText: 'Description'),
              validator: (v) => (v == null || v.trim().isEmpty)
                  ? 'Add a short description'
                  : null,
            ),
            const SizedBox(height: 14),
            if (!shared && widget.entry != _Entry.transfer) ...[
              DropdownButtonFormField<String>(
                initialValue: _currency?.code ?? 'INR',
                decoration: const InputDecoration(labelText: 'Currency'),
                items: [
                  const DropdownMenuItem(value: 'INR', child: Text('INR')),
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
                      ForeignAmount.parse(currency, value ?? '') == null
                      ? 'Enter a valid ${currency.code} amount'
                      : null,
                ),
                const SizedBox(height: 14),
              ],
            ],
            TextFormField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: !shared && _currency != null
                    ? 'Statement amount (INR)'
                    : 'Amount',
                helperText: !shared && _currency != null
                    ? 'Enter the amount posted by your bank in INR'
                    : null,
                helperMaxLines: 2,
                prefixText: '₹ ',
              ),
              validator: (v) => parseRupees(v ?? '') == null
                  ? 'Enter an amount like 250 or 99.50'
                  : null,
            ),
            ..._accountFields(app, shared),
            if (widget.entry != _Entry.transfer)
              TextFormField(
                decoration: const InputDecoration(labelText: 'Category'),
                onChanged: (s) => _category = s,
              ),
            ListTile(
              title: const Text('Transaction date'),
              subtitle: Text('${dayMonth(_date)} ${_date.year}'),
              onTap: () async {
                final d = await showDatePicker(
                  context: context,
                  initialDate: _date,
                  firstDate: DateTime(1900),
                  lastDate: DateTime(2200),
                );
                if (d != null && mounted) setState(() => _date = d);
              },
            ),
            if (shared && widget.entry != _Entry.income) ...[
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
            const SizedBox(height: 28),
            FilledButton(
              onPressed: _save,
              child: const Text('Save transaction'),
            ),
          ],
        ),
      ),
    );
  }
}
