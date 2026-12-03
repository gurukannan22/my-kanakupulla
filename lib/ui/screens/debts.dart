import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_contacts/flutter_contacts.dart';

import '../../app_state.dart';
import '../../domain/amount_calculator.dart';
import '../../domain/debt.dart';
import '../../domain/ledger.dart';
import '../../domain/money.dart';
import '../components.dart' show showTransactionDetails;
import '../theme.dart';
import '../widgets.dart';
import 'add_sheet.dart' show parseRupees;
import 'planner.dart' show confirmRemoval;

String _fullDate(DateTime d) => '${d.day} ${monthShort(d.month)} ${d.year}';

String _plainAmount(int paise) {
  final fraction = paise.abs() % 100;
  final whole = paise ~/ 100;
  return fraction == 0
      ? '$whole'
      : '$whole.${fraction.toString().padLeft(2, '0')}';
}

DateTime _today() {
  final now = DateTime.now();
  return DateTime(now.year, now.month, now.day);
}

/// Asks for contacts access, then opens the system contact picker.
/// Returns the picked name, or `denied` when the person refused access.
Future<({String? name, bool denied})> pickContactName() async {
  try {
    final status = await FlutterContacts.permissions.request(
      PermissionType.read,
    );
    if (status != PermissionStatus.granted &&
        status != PermissionStatus.limited) {
      return (name: null, denied: true);
    }
    final contact = await FlutterContacts.native.showPicker();
    final name = contact?.displayName?.trim();
    return (name: name == null || name.isEmpty ? null : name, denied: false);
  } catch (_) {
    // No contacts support on this platform: fall back to typing the name.
    return (name: null, denied: false);
  }
}

class DebtsScreen extends StatefulWidget {
  const DebtsScreen({super.key});

  @override
  State<DebtsScreen> createState() => _DebtsScreenState();
}

class _DebtsScreenState extends State<DebtsScreen> {
  bool _menuOpen = false;
  bool _searching = false;
  String _query = '';

  Future<void> _start(DebtKind kind) async {
    setState(() => _menuOpen = false);
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => DebtRecordStep(kind: kind),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    bool matches(Debt d) =>
        _query.isEmpty ||
        d.person.toLowerCase().contains(_query) ||
        d.note.toLowerCase().contains(_query);
    final active = app.debts.where((d) => !d.isClosed && matches(d)).toList()
      ..sort((a, b) => b.date.compareTo(a.date));
    final closed = app.debts.where((d) => d.isClosed && matches(d)).toList()
      ..sort(
        (a, b) => (b.closedDate ?? b.date).compareTo(a.closedDate ?? a.date),
      );
    Future<void> delete(Debt d) async {
      if (await confirmRemoval(context) && context.mounted) {
        app.deleteDebt(d);
      }
    }

    return DefaultTabController(
      length: 2,
      child: Stack(
        fit: StackFit.expand,
        children: [
          Scaffold(
            backgroundColor: K.canvas,
            appBar: AppBar(
              backgroundColor: K.appBar,
              foregroundColor: K.text,
              surfaceTintColor: Colors.transparent,
              scrolledUnderElevation: 0,
              title: _searching
                  ? TextField(
                      autofocus: true,
                      style: K.title,
                      cursorColor: K.button,
                      decoration: InputDecoration(
                        hintText: 'Search by name or note',
                        hintStyle: K.body.copyWith(color: K.faint),
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        filled: false,
                      ),
                      onChanged: (v) =>
                          setState(() => _query = v.trim().toLowerCase()),
                    )
                  : const Text('Debts'),
              actions: [
                IconButton(
                  tooltip: _searching ? 'Close search' : 'Search debts',
                  icon: Icon(_searching ? Icons.close : Icons.search),
                  onPressed: () => setState(() {
                    _searching = !_searching;
                    _query = '';
                  }),
                ),
              ],
              bottom: TabBar(
                indicatorColor: K.button,
                labelColor: K.text,
                unselectedLabelColor: K.muted,
                dividerColor: K.divider,
                tabs: [
                  Tab(text: 'Active'),
                  Tab(text: 'Closed'),
                ],
              ),
            ),
            body: TabBarView(
              children: [
                _DebtList(
                  debts: active,
                  emptyTitle: _query.isEmpty
                      ? 'Track what you lent and borrowed'
                      : 'No matching debts',
                  emptyBody: _query.isEmpty
                      ? 'Manage all your debts here. Tap the plus button to add the first one.'
                      : 'Try another name or note.',
                  onRepay: (d) => repayDebtDialog(context, app, d),
                  onForgive: app.forgiveDebt,
                  onDelete: delete,
                  showBalance: app.showBalance,
                ),
                _DebtList(
                  debts: closed,
                  emptyTitle: 'No closed debts yet',
                  emptyBody: 'Repaid or forgiven debts will appear here.',
                  onRepay: null,
                  onForgive: null,
                  onDelete: delete,
                  showBalance: app.showBalance,
                ),
              ],
            ),
          ),
          if (_menuOpen)
            Positioned.fill(
              child: GestureDetector(
                onTap: () => setState(() => _menuOpen = false),
                child: const ColoredBox(color: Color(0x99000000)),
              ),
            ),
          Positioned(
            right: 16,
            bottom: 16 + MediaQuery.paddingOf(context).bottom,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (_menuOpen) ...[
                  _DialPill(
                    label: 'I Lent',
                    icon: Icons.upload_rounded,
                    onTap: () => _start(DebtKind.lent),
                  ),
                  const SizedBox(height: 14),
                  _DialPill(
                    label: 'I Borrowed',
                    icon: Icons.download_rounded,
                    onTap: () => _start(DebtKind.borrowed),
                  ),
                  const SizedBox(height: 18),
                ],
                FloatingActionButton(
                  tooltip: _menuOpen ? 'Close menu' : 'Add a debt',
                  backgroundColor: K.button,
                  foregroundColor: Colors.white,
                  shape: const CircleBorder(),
                  onPressed: () => setState(() => _menuOpen = !_menuOpen),
                  child: AnimatedRotation(
                    turns: _menuOpen ? .125 : 0,
                    duration: const Duration(milliseconds: 180),
                    curve: Curves.easeOut,
                    child: const Icon(Icons.add, size: 28),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _DialPill extends StatelessWidget {
  const _DialPill({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: K.surface,
      elevation: 6,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: K.button),
              const SizedBox(width: 10),
              Text(label, style: K.title),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-screen step: does a record for this debt already exist?
class DebtRecordStep extends StatelessWidget {
  const DebtRecordStep({super.key, required this.kind});
  final DebtKind kind;

  Future<void> _select(BuildContext context) async {
    final record = await Navigator.of(context).push<LedgerTransaction>(
      MaterialPageRoute(builder: (_) => const DebtRecordPicker()),
    );
    if (record == null || !context.mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => DebtFormPage(kind: kind, record: record),
      ),
    );
  }

  Future<void> _skip(BuildContext context) async {
    final picked = await pickContactName();
    if (!context.mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(
        fullscreenDialog: true,
        builder: (_) => DebtFormPage(
          kind: kind,
          initialName: picked.name,
          contactsDenied: picked.denied,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: K.canvas,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: IconButton(
                tooltip: 'Close',
                icon: Icon(Icons.close, color: K.text),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.symmetric(horizontal: 32),
                  child: Column(
                    children: [
                      const _RecordsIllustration(),
                      const SizedBox(height: 36),
                      Text(
                        kind == DebtKind.lent
                            ? 'Is this loan already in your records?'
                            : 'Is this borrowing already in your records?',
                        style: K.h2,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Select a record to define your debt. If you do not have any record, you can create it later.',
                        style: K.body,
                        textAlign: TextAlign.center,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 8, 24, 16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: K.button,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(52),
                      shape: const StadiumBorder(),
                    ),
                    onPressed: () => _select(context),
                    child: const Text('Yes, select record'),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    style: TextButton.styleFrom(
                      foregroundColor: K.button,
                      minimumSize: const Size.fromHeight(48),
                    ),
                    onPressed: () => _skip(context),
                    child: const Text('No, skip'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _RecordsIllustration extends StatelessWidget {
  const _RecordsIllustration();

  @override
  Widget build(BuildContext context) {
    Widget card(Color dot, double width) => Container(
      width: width,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: K.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: K.border),
        boxShadow: const [
          BoxShadow(
            color: Color(0x66000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          CircleAvatar(radius: 12, backgroundColor: dot),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(height: 8, width: 70, color: K.soft),
                const SizedBox(height: 6),
                Container(height: 6, width: 44, color: K.hover),
              ],
            ),
          ),
          Container(height: 8, width: 30, color: K.soft),
        ],
      ),
    );
    return ExcludeSemantics(
      child: SizedBox(
        width: 240,
        height: 170,
        child: Stack(
          alignment: Alignment.center,
          children: [
            Positioned(
              top: 0,
              child: Transform.rotate(
                angle: -.06,
                child: card(K.lilac.fg, 200),
              ),
            ),
            Positioned(
              top: 56,
              child: Transform.rotate(angle: .04, child: card(K.peach.fg, 220)),
            ),
            Positioned(top: 112, child: card(K.button, 240)),
          ],
        ),
      ),
    );
  }
}

/// Lists every record so one can be chosen to prefill a debt.
class DebtRecordPicker extends StatefulWidget {
  const DebtRecordPicker({super.key});

  @override
  State<DebtRecordPicker> createState() => _DebtRecordPickerState();
}

class _DebtRecordPickerState extends State<DebtRecordPicker> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final records =
        app.transactions
            .where(
              (t) =>
                  _query.isEmpty ||
                  t.title.toLowerCase().contains(_query) ||
                  t.category.toLowerCase().contains(_query) ||
                  t.accountLabel.toLowerCase().contains(_query),
            )
            .toList()
          ..sort((a, b) => b.date.compareTo(a.date));
    return Scaffold(
      backgroundColor: K.canvas,
      appBar: AppBar(
        backgroundColor: K.appBar,
        foregroundColor: K.text,
        surfaceTintColor: Colors.transparent,
        title: const Text('Select record'),
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
            child: TextField(
              style: K.bodyStrong,
              decoration: InputDecoration(
                prefixIcon: Icon(Icons.search, color: K.muted),
                hintText: 'Search records',
                hintStyle: K.body.copyWith(color: K.faint),
                filled: true,
                fillColor: K.surface,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide.none,
                ),
              ),
              onChanged: (v) => setState(() => _query = v.trim().toLowerCase()),
            ),
          ),
          Expanded(
            child: records.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _query.isEmpty
                                ? 'No records yet'
                                : 'No matching records',
                            style: K.h3,
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'Go back and skip this step to enter the debt by hand.',
                            style: K.body,
                            textAlign: TextAlign.center,
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: records.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, indent: 72, color: K.divider),
                    itemBuilder: (context, i) {
                      final t = records[i];
                      final linked = app.hasDebtForRecord(t);
                      final (icon, color) = switch (t.kind) {
                        TransactionKind.expense => (
                          Icons.north_east,
                          K.expense,
                        ),
                        TransactionKind.income => (Icons.south_west, K.income),
                        TransactionKind.transfer => (
                          Icons.swap_horiz,
                          K.transfer,
                        ),
                      };
                      return InkWell(
                        onTap: linked
                            ? null
                            : () => Navigator.of(context).pop(t),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 12,
                          ),
                          child: LayoutBuilder(
                            builder: (context, constraints) {
                              final textScale =
                                  MediaQuery.textScalerOf(context).scale(16) /
                                  16;
                              final stackAmount =
                                  constraints.maxWidth < 260 * textScale;
                              final amount = MoneyLabel(
                                app.showBalance
                                    ? money(t.amountPaise, showPaise: true)
                                    : '₹ ••••',
                                style: K.amount.copyWith(color: color),
                              );
                              return Row(
                                children: [
                                  CircleAvatar(
                                    radius: 20,
                                    backgroundColor: color.withValues(
                                      alpha: .18,
                                    ),
                                    child: Icon(icon, size: 20, color: color),
                                  ),
                                  const SizedBox(width: 16),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          t.title,
                                          style: K.title,
                                          maxLines: stackAmount ? 2 : 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        Text(
                                          [
                                            _fullDate(t.date),
                                            if (t.accountLabel.isNotEmpty)
                                              t.accountLabel,
                                          ].join(' · '),
                                          style: K.small,
                                          maxLines: stackAmount ? 2 : 1,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                        if (linked)
                                          Text(
                                            'Already linked to a debt',
                                            style: K.small,
                                          ),
                                        if (stackAmount) ...[
                                          const SizedBox(height: 4),
                                          amount,
                                        ],
                                      ],
                                    ),
                                  ),
                                  if (!stackAmount) ...[
                                    const SizedBox(width: 12),
                                    Flexible(child: amount),
                                  ],
                                ],
                              );
                            },
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

/// The "I Lent" / "I Borrowed" form.
class DebtFormPage extends StatefulWidget {
  const DebtFormPage({
    super.key,
    required this.kind,
    this.record,
    this.initialName,
    this.contactsDenied = false,
  });
  final DebtKind kind;
  final LedgerTransaction? record;
  final String? initialName;
  final bool contactsDenied;

  @override
  State<DebtFormPage> createState() => _DebtFormPageState();
}

class _DebtFormPageState extends State<DebtFormPage> {
  late final _name = TextEditingController(text: widget.initialName ?? '');
  late final _note = TextEditingController(text: widget.record?.title ?? '');
  String? _accountId;
  late int _amountPaise = widget.record?.amountPaise ?? 0;
  late DateTime _date = widget.record?.date ?? _today();
  late DateTime _due = DateTime(_date.year + 1, _date.month, _date.day);
  bool _accountResolved = false;

  bool get _lent => widget.kind == DebtKind.lent;

  @override
  void initState() {
    super.initState();
    if (widget.contactsDenied) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Contacts access is off. Type the name instead.'),
          ),
        );
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_accountResolved) return;
    _accountResolved = true;
    final record = widget.record;
    if (record == null) return;
    final ids = AppScope.of(context).activeAccounts.map((a) => a.id).toSet();
    _accountId = record.postings
        .map((p) => p.accountId)
        .where(ids.contains)
        .firstOrNull;
  }

  @override
  void dispose() {
    _name.dispose();
    _note.dispose();
    super.dispose();
  }

  Future<void> _pickContact() async {
    final picked = await pickContactName();
    if (!mounted) return;
    if (picked.name != null) {
      setState(() => _name.text = picked.name!);
    } else if (picked.denied) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Contacts access is off. Type the name instead.'),
        ),
      );
    }
  }

  Future<void> _editAmount() async {
    final value = await showAmountCalculator(context, _amountPaise);
    if (value != null && mounted) setState(() => _amountPaise = value);
  }

  Future<void> _pickDate({required bool due}) async {
    final current = due ? _due : _date;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: due ? _date : DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (picked == null || !mounted) return;
    setState(() {
      if (due) {
        _due = picked;
      } else {
        _date = picked;
        if (_due.isBefore(picked)) _due = picked;
      }
    });
  }

  void _save() {
    final name = _name.text.trim();
    final messenger = ScaffoldMessenger.of(context);
    if (name.isEmpty) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            _lent ? 'Enter who you lent to.' : 'Enter who you borrowed from.',
          ),
        ),
      );
      return;
    }
    if (_amountPaise <= 0) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Enter an amount greater than zero.')),
      );
      return;
    }
    final app = AppScope.of(context);
    final record = widget.record;
    final debt = Debt(
      id: record == null
          ? 'debt-${DateTime.now().microsecondsSinceEpoch}'
          : 'rec-${record.id}',
      workspaceId: app.workspace,
      kind: widget.kind,
      person: name,
      amountPaise: _amountPaise,
      date: _date,
      dueDate: _due,
      note: _note.text.trim(),
      accountId: _accountId,
    );
    if (record == null) {
      app.addDebt(debt, postToAccount: _accountId != null);
    } else if (!app.addDebtFromRecord(debt, record)) {
      messenger.showSnackBar(
        SnackBar(
          content: Text(
            app.hasDebtForRecord(record)
                ? 'This record is already linked to a debt.'
                : 'This record is no longer available in this workspace.',
          ),
        ),
      );
      return;
    }
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final accounts = app.activeAccounts;
    final valueStyle = K.body.copyWith(fontSize: 17, color: K.text);
    final hintStyle = valueStyle.copyWith(color: K.faint);
    InputDecoration plain(String hint, {Widget? suffix}) => InputDecoration(
      hintText: hint,
      hintStyle: hintStyle,
      border: InputBorder.none,
      enabledBorder: InputBorder.none,
      focusedBorder: InputBorder.none,
      filled: false,
      isDense: true,
      contentPadding: const EdgeInsets.symmetric(vertical: 6),
      suffixIcon: suffix,
    );
    return Scaffold(
      backgroundColor: K.canvas,
      appBar: AppBar(
        backgroundColor: K.appBar,
        foregroundColor: K.text,
        surfaceTintColor: Colors.transparent,
        leading: IconButton(
          tooltip: 'Close',
          icon: const Icon(Icons.close),
          onPressed: () => Navigator.of(context).pop(),
        ),
        title: Text(_lent ? 'I Lent' : 'I Borrowed'),
        actions: [
          IconButton(
            tooltip: 'Save',
            icon: const Icon(Icons.check),
            onPressed: _save,
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(20, 4, 20, 32),
        children: [
          _FieldRow(
            label: 'Name',
            child: TextField(
              controller: _name,
              style: valueStyle,
              cursorColor: K.button,
              textCapitalization: TextCapitalization.words,
              decoration: plain(
                _lent
                    ? 'To whom you have lent?'
                    : 'From whom you have borrowed?',
                suffix: IconButton(
                  tooltip: 'Choose from contacts',
                  icon: Icon(Icons.contacts_outlined, color: K.muted),
                  onPressed: _pickContact,
                ),
              ),
            ),
          ),
          _FieldRow(
            label: 'Description',
            child: TextField(
              controller: _note,
              style: valueStyle,
              cursorColor: K.button,
              textCapitalization: TextCapitalization.sentences,
              decoration: plain('What was it for?'),
            ),
          ),
          _FieldRow(
            label: 'Account',
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String?>(
                isExpanded: true,
                value: _accountId,
                dropdownColor: K.surface,
                iconEnabledColor: K.muted,
                style: valueStyle,
                hint: Text('Select an account, please.', style: hintStyle),
                items: [
                  if (_accountId != null)
                    DropdownMenuItem<String?>(
                      value: null,
                      child: Text('No account', style: valueStyle),
                    ),
                  for (final a in accounts)
                    DropdownMenuItem<String?>(
                      value: a.id,
                      child: Text(
                        a.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                ],
                onChanged: (v) => setState(() => _accountId = v),
              ),
            ),
          ),
          _FieldRow(
            label: 'Amount in INR',
            onTap: _editAmount,
            child: Text(_plainAmount(_amountPaise), style: valueStyle),
          ),
          _FieldRow(
            label: 'Date',
            onTap: () => _pickDate(due: false),
            child: Text(_fullDate(_date), style: valueStyle),
          ),
          _FieldRow(
            label: 'Due date',
            onTap: () => _pickDate(due: true),
            child: Text(_fullDate(_due), style: valueStyle),
          ),
          if (widget.record != null) ...[
            const SizedBox(height: 16),
            Text(
              'Linked to the record "${widget.record!.title}". Account balances stay as they are.',
              style: K.small,
            ),
          ] else if (_accountId != null) ...[
            const SizedBox(height: 16),
            Text(
              _lent
                  ? 'The amount will be taken out of this account.'
                  : 'The amount will be added to this account.',
              style: K.small,
            ),
          ],
        ],
      ),
    );
  }
}

class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.label, required this.child, this.onTap});
  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: K.label),
          const SizedBox(height: 6),
          SizedBox(width: double.infinity, child: child),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onTap == null)
          content
        else
          Semantics(
            button: true,
            child: InkWell(onTap: onTap, child: content),
          ),
        Divider(height: 1, color: K.divider),
      ],
    );
  }
}

/// Calculator dialog for entering an amount. Returns paise, or null on cancel.
Future<int?> showAmountCalculator(BuildContext context, int initialPaise) =>
    showDialog<int>(
      context: context,
      builder: (_) => _CalculatorDialog(initialPaise: initialPaise),
    );

class _CalculatorDialog extends StatefulWidget {
  const _CalculatorDialog({required this.initialPaise});
  final int initialPaise;

  @override
  State<_CalculatorDialog> createState() => _CalculatorDialogState();
}

class _CalculatorDialogState extends State<_CalculatorDialog> {
  final _calc = AmountCalculator();

  static const _rows = [
    ['7', '8', '9', '÷'],
    ['4', '5', '6', '×'],
    ['1', '2', '3', '−'],
    ['.', '0', '=', '+'],
  ];

  @override
  void initState() {
    super.initState();
    if (widget.initialPaise > 0) _calc.setAmount(widget.initialPaise);
  }

  void _press(String key) {
    HapticFeedback.selectionClick();
    setState(() => _calc.press(key));
  }

  void _insert() {
    if (!_calc.finish()) {
      setState(() {});
      return;
    }
    if (_calc.input.isEmpty) {
      Navigator.of(context).pop(0);
      return;
    }
    final paise = _calc.amountPaise;
    if (paise == null) {
      setState(() => _calc.error = 'Enter an amount greater than zero');
      return;
    }
    Navigator.of(context).pop(paise);
  }

  Widget _key(String key) {
    final label = switch (key) {
      '÷' => 'Divide',
      '×' => 'Multiply',
      '−' => 'Subtract',
      '+' => 'Add',
      '=' => 'Calculate',
      '.' => 'Decimal point',
      _ => key,
    };
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.all(5),
        child: Semantics(
          button: true,
          label: label,
          excludeSemantics: true,
          child: Material(
            color: K.keypad,
            borderRadius: BorderRadius.circular(6),
            child: InkWell(
              borderRadius: BorderRadius.circular(6),
              onTap: () => _press(key),
              child: SizedBox(
                height: 58,
                child: Center(
                  child: Text(
                    key,
                    style: TextStyle(
                      fontSize: 24,
                      fontWeight: FontWeight.w300,
                      color: K.text,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final input = _calc.input.isEmpty ? '0' : _calc.input;
    final display = _calc.pending == null ? input : '$input ${_calc.pending}';
    return Dialog(
      backgroundColor: K.surface,
      surfaceTintColor: Colors.transparent,
      insetPadding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(28, 18, 12, 14),
              child: Row(
                children: [
                  Expanded(
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Text(
                        display,
                        style: TextStyle(
                          fontSize: 32,
                          fontWeight: FontWeight.w400,
                          color: K.button,
                        ),
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: 'Delete digit',
                    icon: Icon(Icons.backspace, color: K.button),
                    onPressed: () => _press('⌫'),
                  ),
                ],
              ),
            ),
            if (_calc.error case final error?)
              Padding(
                padding: const EdgeInsets.fromLTRB(28, 0, 28, 10),
                child: Text(
                  error,
                  style: K.small.copyWith(color: K.destructive),
                ),
              ),
            Divider(height: 1, color: K.divider),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 18, 20, 8),
              child: Column(
                children: [
                  for (final row in _rows)
                    Row(children: [for (final key in row) _key(key)]),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
              child: Row(
                children: [
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: K.muted),
                    onPressed: () => _press('AC'),
                    child: const Text('Clear'),
                  ),
                  const Spacer(),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: K.button),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Cancel'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(foregroundColor: K.button),
                    onPressed: _insert,
                    child: const Text('Insert'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DebtList extends StatelessWidget {
  const _DebtList({
    required this.debts,
    required this.emptyTitle,
    required this.emptyBody,
    required this.onRepay,
    required this.onForgive,
    required this.onDelete,
    required this.showBalance,
  });
  final List<Debt> debts;
  final String emptyTitle, emptyBody;
  final ValueChanged<Debt>? onRepay, onForgive;
  final ValueChanged<Debt> onDelete;
  final bool showBalance;

  @override
  Widget build(BuildContext context) {
    if (debts.isEmpty) {
      return Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ExcludeSemantics(
                child: Container(
                  width: 168,
                  height: 168,
                  decoration: BoxDecoration(
                    color: K.surface,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    Icons.volunteer_activism,
                    size: 76,
                    color: K.button,
                  ),
                ),
              ),
              const SizedBox(height: 28),
              Text(emptyTitle, style: K.h2, textAlign: TextAlign.center),
              const SizedBox(height: 8),
              Text(emptyBody, style: K.body, textAlign: TextAlign.center),
            ],
          ),
        ),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(K.pad, 14, K.pad, 104),
      itemCount: debts.length,
      separatorBuilder: (_, _) => const SizedBox(height: 10),
      itemBuilder: (context, i) {
        final d = debts[i];
        final header = d.kind == DebtKind.lent
            ? '${d.person.toUpperCase()} OWES ME'
            : 'I OWE ${d.person.toUpperCase()}';
        final statusLabel = switch (d.status) {
          DebtStatus.active => showBalance ? money(d.remainingPaise) : '₹ ••••',
          DebtStatus.repaid => 'Repaid',
          DebtStatus.forgiven => 'Forgiven',
        };
        final displayDate = d.closedDate ?? d.date;
        return KCard(
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => DebtRecordsPage(debtId: d.id),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(header, style: K.eyebrow),
              const SizedBox(height: 8),
              Row(
                children: [
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: K.soft,
                    child: Icon(Icons.person_outline, color: K.muted),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: AdaptivePair(
                      primary: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(d.person, style: K.title),
                          Text(
                            d.note.isEmpty
                                ? (d.kind == DebtKind.lent
                                      ? 'Lent'
                                      : 'Borrowed')
                                : d.note,
                            style: K.body,
                          ),
                          if (d.dueDate != null && !d.isClosed)
                            Text(
                              'Due ${d.dueDate!.day}/${d.dueDate!.month}/${d.dueDate!.year}',
                              style: K.small.copyWith(
                                color: d.dueDate!.isBefore(DateTime.now())
                                    ? K.destructive
                                    : K.muted,
                              ),
                            ),
                        ],
                      ),
                      secondary: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          MoneyLabel(
                            statusLabel,
                            style: K.amount.copyWith(
                              color: d.status == DebtStatus.active
                                  ? (d.kind == DebtKind.lent
                                        ? K.positive
                                        : K.destructive)
                                  : K.muted,
                            ),
                          ),
                          Text(
                            '${displayDate.day}/${displayDate.month}/${displayDate.year}',
                            style: K.small,
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              if (d.status == DebtStatus.active && d.repaidPaise > 0) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: (d.repaidPaise / d.amountPaise).clamp(0.0, 1.0),
                  backgroundColor: K.soft,
                  color: K.green,
                ),
                const SizedBox(height: 4),
                Text(
                  'Repaid ${showBalance ? money(d.repaidPaise) : '₹ ••••'} of ${showBalance ? money(d.amountPaise) : '₹ ••••'}',
                  style: K.small,
                ),
              ],
              const SizedBox(height: 8),
              Wrap(
                spacing: 4,
                children: [
                  if (onRepay != null)
                    TextButton(
                      onPressed: () => onRepay!(d),
                      child: const Text('Record repayment'),
                    ),
                  if (onForgive != null)
                    TextButton(
                      onPressed: () => onForgive!(d),
                      child: const Text('Forgive'),
                    ),
                  TextButton(
                    onPressed: () => onDelete(d),
                    child: Text(
                      'Delete debt',
                      style: TextStyle(color: K.destructive),
                    ),
                  ),
                ],
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Repayment dialog shared by the debts list and Debt Records.
Future<void> repayDebtDialog(
  BuildContext context,
  AppController app,
  Debt debt,
) async {
  var amountInput =
      '${debt.remainingPaise ~/ 100}.${(debt.remainingPaise % 100).toString().padLeft(2, '0')}';
  var updateAccount = app.activeAccounts.isNotEmpty;
  String? accountId = debt.accountId == null
      ? app.activeAccounts.firstOrNull?.id
      : app.activeAccounts.where((a) => a.id == debt.accountId).firstOrNull?.id;
  final key = GlobalKey<FormState>();

  final save = await showDialog<bool>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setState) => AlertDialog(
        scrollable: true,
        insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
        title: Text(
          debt.kind == DebtKind.lent
              ? 'Repayment from ${debt.person}'
              : 'Repayment to ${debt.person}',
        ),
        content: Form(
          key: key,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                initialValue: amountInput,
                onChanged: (text) => amountInput = text,
                autofocus: true,
                keyboardType: const TextInputType.numberWithOptions(
                  decimal: true,
                ),
                decoration: const InputDecoration(
                  labelText: 'Amount',
                  prefixText: '₹ ',
                ),
                validator: (s) {
                  final p = parseRupees(s ?? '');
                  if (p == null || p > debt.remainingPaise) {
                    return 'Enter up to ${money(debt.remainingPaise, showPaise: true)}';
                  }
                  return null;
                },
              ),
              if (app.activeAccounts.isNotEmpty) ...[
                const SizedBox(height: 8),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  value: updateAccount,
                  onChanged: (v) => setState(() => updateAccount = v ?? false),
                  title: const Text('Update account balance'),
                ),
                if (updateAccount)
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    initialValue: accountId,
                    decoration: const InputDecoration(labelText: 'Account'),
                    items: [
                      for (final a in app.activeAccounts)
                        DropdownMenuItem(
                          value: a.id,
                          child: Text(
                            a.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (v) => setState(() => accountId = v),
                    validator: (v) =>
                        updateAccount &&
                            !app.activeAccounts.any((a) => a.id == v)
                        ? 'Choose an active account'
                        : null,
                  ),
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (key.currentState!.validate()) Navigator.pop(c, true);
            },
            child: const Text('Record'),
          ),
        ],
      ),
    ),
  );
  final amount = parseRupees(amountInput);
  if (save == true && amount != null && context.mounted) {
    final saved = app.repayDebt(
      debt,
      amount,
      accountId: updateAccount ? accountId : null,
    );
    if (!saved) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This debt or account changed. Open repayment again.'),
        ),
      );
    }
  }
}

/// Money in (+) or out (−) for one of a debt's records, as seen from the
/// person's own accounts.
int debtRecordSigned(LedgerTransaction t) => switch (t.kind) {
  TransactionKind.income => t.amountPaise,
  TransactionKind.expense => -t.amountPaise,
  TransactionKind.transfer =>
    t.postings
        .where((p) => p.accountId != 'equity')
        .fold(0, (sum, p) => sum + p.amountPaise),
};

/// Every record tied to one debt, with its running total.
class DebtRecordsPage extends StatelessWidget {
  const DebtRecordsPage({super.key, required this.debtId});
  final String debtId;

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final debt = app.debts.where((d) => d.id == debtId).firstOrNull;
    if (debt == null) {
      return Scaffold(
        backgroundColor: K.canvas,
        appBar: AppBar(
          backgroundColor: K.appBar,
          foregroundColor: K.text,
          title: const Text('Debt Records'),
        ),
        body: Center(child: Text('This debt was deleted.', style: K.body)),
      );
    }
    final records = app.recordsForDebt(debt);
    final total = records.fold(0, (sum, t) => sum + debtRecordSigned(t));
    final kindWord = debt.kind == DebtKind.lent ? 'Lent' : 'Borrowed';

    Future<void> delete() async {
      if (await confirmRemoval(context) && context.mounted) {
        Navigator.of(context).pop();
        app.deleteDebt(debt);
      }
    }

    return Scaffold(
      backgroundColor: K.canvas,
      appBar: AppBar(
        backgroundColor: K.appBar,
        foregroundColor: K.text,
        surfaceTintColor: Colors.transparent,
        scrolledUnderElevation: 0,
        title: const Text('Debt Records'),
        actions: [
          PopupMenuButton<String>(
            tooltip: 'More options',
            icon: const Icon(Icons.more_vert),
            color: K.surface,
            onSelected: (v) {
              switch (v) {
                case 'reopen':
                  app.reopenDebt(debt);
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Moved to active debts.')),
                  );
                case 'repay':
                  repayDebtDialog(context, app, debt);
                case 'forgive':
                  app.forgiveDebt(debt);
                case 'delete':
                  delete();
              }
            },
            itemBuilder: (_) => [
              if (debt.isClosed)
                const PopupMenuItem(
                  value: 'reopen',
                  child: Text('Move to active debts'),
                )
              else ...[
                const PopupMenuItem(
                  value: 'repay',
                  child: Text('Record repayment'),
                ),
                const PopupMenuItem(value: 'forgive', child: Text('Forgive')),
              ],
              const PopupMenuItem(value: 'delete', child: Text('Delete debt')),
            ],
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: K.surface,
            padding: const EdgeInsets.symmetric(
              horizontal: K.pad,
              vertical: 14,
            ),
            child: Row(
              children: [
                Text('Total:', style: K.bodyStrong),
                const Spacer(),
                MoneyLabel(
                  app.showBalance
                      ? money(total, showPaise: true, signed: total != 0)
                      : '₹ ••••',
                  style: K.amount.copyWith(
                    color: total > 0
                        ? K.positive
                        : total < 0
                        ? K.destructive
                        : K.text,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: records.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(32),
                      child: Text(
                        'No records are linked to this debt yet. Repayments '
                        'you post to an account will show up here.',
                        style: K.body,
                        textAlign: TextAlign.center,
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.only(bottom: 24),
                    itemCount: records.length,
                    separatorBuilder: (_, _) =>
                        Divider(height: 1, color: K.divider),
                    itemBuilder: (context, i) {
                      final t = records[i];
                      final signed = debtRecordSigned(t);
                      final flow = signed >= 0
                          ? '${debt.person} → Me'
                          : 'Me → ${debt.person}';
                      return _DebtRecordRow(
                        record: t,
                        signed: signed,
                        note: '$flow : $kindWord - ${debt.person}',
                        showBalance: app.showBalance,
                        onTap: () => showTransactionDetails(context, t),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _DebtRecordRow extends StatelessWidget {
  const _DebtRecordRow({
    required this.record,
    required this.signed,
    required this.note,
    required this.showBalance,
    required this.onTap,
  });
  final LedgerTransaction record;
  final int signed;
  final String note;
  final bool showBalance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = categoryTone(record.category);
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: K.pad, vertical: 12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: tone.bg,
                    child: Icon(
                      categoryIcon(record.category),
                      color: tone.fg,
                      size: 22,
                    ),
                  ),
                  if (record.status == RecordStatus.verified)
                    Positioned(
                      right: -2,
                      bottom: -2,
                      child: Container(
                        decoration: BoxDecoration(
                          color: K.positive,
                          shape: BoxShape.circle,
                          border: Border.all(color: K.canvas, width: 2),
                        ),
                        padding: const EdgeInsets.all(1),
                        child: Icon(Icons.check, size: 11, color: K.canvas),
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(record.category, style: K.title),
                  Text(record.accountLabel, style: K.body),
                  Text(
                    note,
                    style: K.small.copyWith(fontStyle: FontStyle.italic),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 12),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                MoneyLabel(
                  showBalance
                      ? money(signed, showPaise: true, signed: true)
                      : '₹ ••••',
                  style: K.bodyStrong.copyWith(
                    color: signed >= 0 ? K.positive : K.destructive,
                  ),
                ),
                Text(dayMonth(record.date), style: K.small),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
