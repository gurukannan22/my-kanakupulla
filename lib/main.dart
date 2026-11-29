import 'package:flutter/material.dart' hide Visibility;

import 'data/demo_repository.dart';
import 'domain/ledger.dart';

void main() => runApp(const FinanceApp());

const ink = Color(0xff1c2825);
const muted = Color(0xff697772);
const accent = Color(0xff315f50);
const canvas = Color(0xfff6f7f3);

String money(int paise) {
  final negative = paise < 0;
  final digits = (paise.abs() ~/ 100).toString();
  final last = digits.length > 3 ? digits.substring(digits.length - 3) : digits;
  var prefix = digits.length > 3 ? digits.substring(0, digits.length - 3) : '';
  final groups = <String>[];
  while (prefix.length > 2) {
    groups.insert(0, prefix.substring(prefix.length - 2));
    prefix = prefix.substring(0, prefix.length - 2);
  }
  if (prefix.isNotEmpty) groups.insert(0, prefix);
  final fraction = paise.abs() % 100;
  return '${negative ? '−' : ''}₹${groups.isEmpty ? '' : '${groups.join(',')},'}$last${fraction == 0 ? '' : '.${fraction.toString().padLeft(2, '0')}'}';
}

class FinanceApp extends StatelessWidget {
  const FinanceApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
    debugShowCheckedModeBanner: false,
    title: 'Kanakupulla',
    theme: ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: accent,
        surface: Colors.white,
      ),
      scaffoldBackgroundColor: canvas,
      fontFamily: 'Roboto',
      appBarTheme: const AppBarTheme(
        backgroundColor: canvas,
        foregroundColor: ink,
        elevation: 0,
      ),
      textTheme: const TextTheme(
        bodyMedium: TextStyle(color: ink),
        bodySmall: TextStyle(color: muted),
      ),
      navigationBarTheme: NavigationBarThemeData(
        backgroundColor: Colors.white,
        indicatorColor: const Color(0xffe0ebe4),
        labelTextStyle: WidgetStateProperty.all(
          const TextStyle(fontSize: 11, fontWeight: FontWeight.w600),
        ),
      ),
    ),
    home: const FinanceHome(),
  );
}

class FinanceHome extends StatefulWidget {
  const FinanceHome({super.key});
  @override
  State<FinanceHome> createState() => _FinanceHomeState();
}

class _FinanceHomeState extends State<FinanceHome> {
  final LedgerRepository repo = DemoRepository();
  int tab = 0;
  String workspace = 'me';
  String filter = 'All';
  String get workspaceName => switch (workspace) {
    'me' => 'My finances',
    'partner' => 'Partner',
    _ => 'Together',
  };
  void add() async {
    final t = await showModalBottomSheet<LedgerTransaction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => EntrySheet(workspace: workspace),
    );
    if (t != null) setState(() => repo.addTransaction(t));
  }

  @override
  Widget build(BuildContext context) {
    final tx = repo.transactionsFor(workspace);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 20,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'KANAKUPULLA',
              style: TextStyle(
                fontSize: 11,
                letterSpacing: 1.6,
                fontWeight: FontWeight.w700,
                color: muted,
              ),
            ),
            PopupMenuButton<String>(
              padding: EdgeInsets.zero,
              onSelected: (v) => setState(() => workspace = v),
              itemBuilder: (_) => const [
                PopupMenuItem(value: 'me', child: Text('My finances')),
                PopupMenuItem(value: 'partner', child: Text('Partner')),
                PopupMenuItem(value: 'together', child: Text('Together')),
              ],
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    workspaceName,
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const Icon(Icons.keyboard_arrow_down, size: 21),
                ],
              ),
            ),
          ],
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 20),
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: const Color(0xffe8eee9),
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'DEMO',
                  style: TextStyle(
                    fontSize: 10,
                    letterSpacing: .8,
                    color: accent,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 100),
          children: [
            if (workspace != 'me')
              Padding(
                padding: const EdgeInsets.only(bottom: 16),
                child: Note(
                  workspace == 'partner'
                      ? 'Only explicitly shared records will appear here. No partner data is connected.'
                      : 'Together includes shared demo records only; private finances are excluded.',
                ),
              ),
            if (tab == 0) ...home(tx),
            if (tab == 1) ...activity(tx),
            if (tab == 2) ...plan(),
            if (tab == 3) ...accounts(),
          ],
        ),
      ),
      floatingActionButton: workspace == 'partner'
          ? null
          : FloatingActionButton.extended(
              onPressed: add,
              backgroundColor: accent,
              foregroundColor: Colors.white,
              elevation: 1,
              icon: const Icon(Icons.add),
              label: const Text('Add transaction'),
            ),
      bottomNavigationBar: NavigationBar(
        selectedIndex: tab,
        onDestinationSelected: (i) => setState(() => tab = i),
        destinations: const [
          NavigationDestination(
            icon: Icon(Icons.home_outlined),
            selectedIcon: Icon(Icons.home),
            label: 'Home',
          ),
          NavigationDestination(
            icon: Icon(Icons.receipt_long_outlined),
            selectedIcon: Icon(Icons.receipt_long),
            label: 'Activity',
          ),
          NavigationDestination(
            icon: Icon(Icons.pie_chart_outline),
            selectedIcon: Icon(Icons.pie_chart),
            label: 'Plan',
          ),
          NavigationDestination(
            icon: Icon(Icons.account_balance_wallet_outlined),
            selectedIcon: Icon(Icons.account_balance_wallet),
            label: 'Accounts',
          ),
        ],
      ),
    );
  }

  List<Widget> home(List<LedgerTransaction> tx) => [
    const Text(
      'A clearer view of your money',
      style: TextStyle(fontSize: 14, color: muted),
    ),
    const SizedBox(height: 20),
    Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'OVERVIEW · DEMO',
            style: TextStyle(
              color: muted,
              fontWeight: FontWeight.w700,
              letterSpacing: 1,
              fontSize: 11,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            workspace == 'me'
                ? '₹2,24,550'
                : workspace == 'together'
                ? '₹45,000'
                : '—',
            style: const TextStyle(
              fontSize: 34,
              fontWeight: FontWeight.w700,
              letterSpacing: -1,
            ),
          ),
          const SizedBox(height: 4),
          const Text(
            'Illustrative account balance',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 22),
          const Divider(),
          const SizedBox(height: 8),
          const Row(
            children: [
              Expanded(child: Metric('Income', '₹85,000')),
              Expanded(child: Metric('Spending', '₹42,350')),
            ],
          ),
          const SizedBox(height: 7),
          const Text(
            'Example monthly figures; not calculated from demo activity.',
            style: TextStyle(fontSize: 11, color: muted),
          ),
        ],
      ),
    ),
    const SizedBox(height: 26),
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const SectionTitle('Recent activity'),
        TextButton(
          onPressed: () => setState(() => tab = 1),
          child: const Text('See all'),
        ),
      ],
    ),
    if (tx.isEmpty)
      const Empty('No shared activity to show yet.')
    else
      ...tx.take(3).map(transactionTile),
    const SizedBox(height: 20),
    Panel(
      child: Row(
        children: [
          const Icon(Icons.fact_check_outlined, color: accent),
          const SizedBox(width: 14),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Check your statements',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 4),
                Text(
                  'See how a monthly review works.',
                  style: TextStyle(color: muted, fontSize: 13),
                ),
              ],
            ),
          ),
          IconButton(
            onPressed: reconcile,
            icon: const Icon(Icons.arrow_forward),
          ),
        ],
      ),
    ),
  ];
  List<Widget> activity(List<LedgerTransaction> tx) {
    final visible = tx
        .where((t) => filter == 'All' || t.kind.name == filter.toLowerCase())
        .toList();
    return [
      const SectionTitle('Activity'),
      const SizedBox(height: 5),
      const Text(
        'Your transactions, in one place.',
        style: TextStyle(color: muted),
      ),
      const SizedBox(height: 16),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: ['All', 'Expense', 'Income', 'Transfer']
              .map(
                (f) => Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f),
                    selected: filter == f,
                    onSelected: (_) => setState(() => filter = f),
                  ),
                ),
              )
              .toList(),
        ),
      ),
      const SizedBox(height: 18),
      if (visible.isEmpty)
        const Empty('No transactions in this view.')
      else
        ...visible.map(transactionTile),
    ];
  }

  List<Widget> plan() => [
    const SectionTitle('Your plan'),
    const SizedBox(height: 5),
    const Text('Illustrative monthly plan', style: TextStyle(color: muted)),
    const SizedBox(height: 20),
    Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'SPENDING PLAN',
            style: TextStyle(
              color: muted,
              letterSpacing: 1,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          const Text(
            '₹12,650 left',
            style: TextStyle(fontSize: 26, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 5),
          const Text(
            '₹42,350 of ₹55,000 planned',
            style: TextStyle(color: muted),
          ),
          const SizedBox(height: 16),
          LinearProgressIndicator(
            value: .77,
            minHeight: 7,
            borderRadius: BorderRadius.circular(8),
            backgroundColor: const Color(0xffe7eee9),
            color: accent,
          ),
        ],
      ),
    ),
    const SizedBox(height: 24),
    const SectionTitle('Goals'),
    const SizedBox(height: 12),
    const Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Emergency fund',
            style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
          ),
          SizedBox(height: 8),
          Text('₹1,80,000 of ₹3,00,000', style: TextStyle(color: muted)),
          SizedBox(height: 14),
          LinearProgressIndicator(
            value: .6,
            minHeight: 7,
            color: accent,
            backgroundColor: Color(0xffe7eee9),
          ),
        ],
      ),
    ),
  ];
  List<Widget> accounts() {
    final accounts = repo.accountsFor(workspace);
    return [
      const SectionTitle('Accounts'),
      const SizedBox(height: 5),
      const Text(
        'Balances and statement review',
        style: TextStyle(color: muted),
      ),
      const SizedBox(height: 20),
      if (accounts.isEmpty)
        const Empty('No accounts shared in this workspace.')
      else
        ...accounts.map(
          (a) => Panel(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: CircleAvatar(
                backgroundColor: const Color(0xffe8eee9),
                child: Icon(
                  a.kind == AccountKind.liability
                      ? Icons.credit_card
                      : Icons.account_balance_outlined,
                  color: accent,
                ),
              ),
              title: Text(
                a.name,
                style: const TextStyle(fontWeight: FontWeight.w600),
              ),
              subtitle: Text(
                a.visibility == Visibility.shared
                    ? 'Shared · demo'
                    : 'Private · demo',
              ),
              trailing: const Text('Demo', style: TextStyle(color: muted)),
            ),
          ),
        ),
      const SizedBox(height: 18),
      OutlinedButton.icon(
        onPressed: reconcile,
        icon: const Icon(Icons.fact_check_outlined),
        label: const Text('Preview statement review'),
      ),
    ];
  }

  Widget transactionTile(LedgerTransaction t) => Column(
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
          backgroundColor: const Color(0xffe8eee9),
          child: Icon(
            t.kind == TransactionKind.income
                ? Icons.south_west
                : t.kind == TransactionKind.transfer
                ? Icons.swap_horiz
                : Icons.north_east,
            color: accent,
            size: 20,
          ),
        ),
        title: Text(
          t.title,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Text(
          '${t.date.day}/${t.date.month}/${t.date.year} · ${t.status == RecordStatus.verified ? 'Verified' : 'Provisional'}',
          style: const TextStyle(fontSize: 12, color: muted),
        ),
        trailing: Text(
          '${t.kind == TransactionKind.expense
              ? '−'
              : t.kind == TransactionKind.income
              ? '+'
              : ''}${money(t.amountPaise)}',
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
      ),
      const Divider(height: 1, color: Color(0xffe5eae6)),
    ],
  );
  void reconcile() =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const ReconciliationPage()));
}

class EntrySheet extends StatefulWidget {
  const EntrySheet({super.key, required this.workspace});
  final String workspace;
  @override
  State<EntrySheet> createState() => _EntrySheetState();
}

class _EntrySheetState extends State<EntrySheet> {
  final title = TextEditingController();
  final amount = TextEditingController();
  final form = GlobalKey<FormState>();
  TransactionKind kind = TransactionKind.expense;
  @override
  void dispose() {
    title.dispose();
    amount.dispose();
    super.dispose();
  }

  int? parseAmount(String value) {
    final match = RegExp(r'^(\d{1,9})(?:\.(\d{1,2}))?$')
        .firstMatch(value.trim());
    if (match == null) return null;
    return int.parse(match[1]!) * 100 +
        int.parse((match[2] ?? '').padRight(2, '0'));
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      20,
      20,
      MediaQuery.viewInsetsOf(context).bottom + 24,
    ),
    child: Form(
      key: form,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Add transaction',
              style: TextStyle(fontSize: 23, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 5),
            const Text(
              'Saved in this demo session only.',
              style: TextStyle(color: muted),
            ),
            const SizedBox(height: 20),
            SegmentedButton<TransactionKind>(
              segments: const [
                ButtonSegment(
                  value: TransactionKind.expense,
                  label: Text('Expense'),
                ),
                ButtonSegment(
                  value: TransactionKind.income,
                  label: Text('Income'),
                ),
                ButtonSegment(
                  value: TransactionKind.transfer,
                  label: Text('Transfer'),
                ),
              ],
              selected: {kind},
              onSelectionChanged: (v) => setState(() => kind = v.first),
            ),
            const SizedBox(height: 16),
            TextFormField(
              controller: title,
              decoration: const InputDecoration(
                labelText: 'Description',
                border: OutlineInputBorder(),
              ),
              validator: (v) =>
                  v == null || v.trim().isEmpty ? 'Enter a description' : null,
            ),
            const SizedBox(height: 14),
            TextFormField(
              controller: amount,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Amount in rupees',
                prefixText: '₹ ',
                border: OutlineInputBorder(),
              ),
              validator: (v) {
                final n = parseAmount(v ?? '');
                return n == null || n <= 0
                    ? 'Enter a positive amount with up to two decimal places'
                    : null;
              },
            ),
            const SizedBox(height: 12),
            const Text(
              'Demo posting uses a placeholder account and category.',
              style: TextStyle(fontSize: 12, color: muted),
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: () {
                  if (!form.currentState!.validate()) return;
                  final n = parseAmount(amount.text)!;
                  final signed = kind == TransactionKind.income ? n : -n;
                  Navigator.pop(
                    context,
                    LedgerTransaction(
                      id: DateTime.now().microsecondsSinceEpoch.toString(),
                      workspaceId: widget.workspace,
                      title: title.text.trim(),
                      date: DateTime.now(),
                      kind: kind,
                      visibility: widget.workspace == 'together'
                          ? Visibility.shared
                          : Visibility.private,
                      postings: [
                        Posting(
                          widget.workspace == 'together' ? 'shared' : 'bank',
                          signed,
                        ),
                        Posting(
                          kind == TransactionKind.transfer
                              ? 'transfer-placeholder'
                              : kind.name,
                          -signed,
                        ),
                      ],
                    ),
                  );
                },
                child: const Text('Save transaction'),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class ReconciliationPage extends StatelessWidget {
  const ReconciliationPage({super.key});
  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Statement review')),
    body: ListView(
      padding: const EdgeInsets.all(20),
      children: [
        const Note('Preview only. No statement is uploaded or changed.'),
        const SizedBox(height: 24),
        const Text(
          'Review a difference',
          style: TextStyle(fontSize: 25, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 8),
        const Text(
          'A statement can help you verify a provisional transaction. Here is an example of a proposed correction.',
          style: TextStyle(color: muted, height: 1.5),
        ),
        const SizedBox(height: 20),
        const Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'EXAMPLE · AMOUNT MISMATCH',
                style: TextStyle(
                  color: muted,
                  fontSize: 11,
                  letterSpacing: 1,
                  fontWeight: FontWeight.bold,
                ),
              ),
              SizedBox(height: 16),
              Text(
                'Online purchase',
                style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
              ),
              SizedBox(height: 12),
              ReviewRow('Original SMS record', '₹2,499'),
              ReviewRow('Statement amount', '₹2,399'),
              Divider(),
              ReviewRow('Proposed change', '−₹100'),
              SizedBox(height: 8),
              Text(
                'The original record, source and reason would remain in an audit history. Categories, notes and sharing choices would be preserved.',
                style: TextStyle(color: muted, height: 1.45),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        const Text(
          'Import, matching, approval and audit storage are not implemented yet.',
          style: TextStyle(color: muted, fontSize: 12),
        ),
      ],
    ),
  );
}

class ReviewRow extends StatelessWidget {
  const ReviewRow(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(color: muted)),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w700)),
      ],
    ),
  );
}

class Panel extends StatelessWidget {
  const Panel({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: 10),
    padding: const EdgeInsets.all(18),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: const Color(0xffe5eae6)),
    ),
    child: child,
  );
}

class Note extends StatelessWidget {
  const Note(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: const Color(0xffe9f0eb),
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      text,
      style: const TextStyle(color: accent, height: 1.4, fontSize: 13),
    ),
  );
}

class Empty extends StatelessWidget {
  const Empty(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 24),
    child: Text(text, style: const TextStyle(color: muted)),
  );
}

class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key});
  final String text;
  @override
  Widget build(BuildContext context) => Text(
    text,
    style: const TextStyle(
      fontSize: 21,
      fontWeight: FontWeight.w700,
      letterSpacing: -.3,
    ),
  );
}

class Metric extends StatelessWidget {
  const Metric(this.label, this.value, {super.key});
  final String label, value;
  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: const TextStyle(color: muted, fontSize: 12)),
      const SizedBox(height: 5),
      Text(
        value,
        style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
      ),
    ],
  );
}
