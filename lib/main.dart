import 'package:flutter/material.dart' hide Visibility;

import 'data/demo_repository.dart';
import 'domain/ledger.dart';

void main() => runApp(const FinanceApp());

const ink = Color(0xff1c2825);
const muted = Color(0xff697772);
const accent = Color(0xff17674d);
const canvas = Color(0xfff8f7f4);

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
  String workspace = 'together';
  String goalFilter = 'All';
  String transactionFilter = 'All';
  bool showBalance = true;

  Future<void> add() async {
    if (workspace == 'partner') return;
    final t = await showModalBottomSheet<LedgerTransaction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (_) => EntrySheet(workspace: workspace),
    );
    if (t != null && mounted) setState(() => repo.addTransaction(t));
  }

  void reconcile() =>
      Navigator.of(context)
          .push(MaterialPageRoute(builder: (_) => const ReconciliationPage()));
  void showMorePage(String title, List<Widget> children) =>
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (_) => Scaffold(
            appBar: AppBar(title: Text(title)),
            body: ListView(
              padding: const EdgeInsets.all(20),
              children: children,
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final tx = repo.transactionsFor(workspace);
    return Scaffold(
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.fromLTRB(18, 12, 18, 22),
          children: [
            if (tab == 0) ...home(tx),
            if (tab == 1) ...transactions(tx),
            if (tab == 2) ...goals(),
            if (tab == 3) ...more(),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        top: false,
        child: Container(
          height: 66,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: Color(0xffe8e8e5))),
          ),
          child: Row(
            children: [
              navItem(0, Icons.home_outlined, Icons.home, 'Home'),
              navItem(
                1,
                Icons.receipt_long_outlined,
                Icons.receipt_long,
                'Transactions',
              ),
              Expanded(
                child: Center(
                  child: Semantics(
                    label: 'Add transaction',
                    button: true,
                    child: InkWell(
                      onTap: workspace == 'partner' ? null : add,
                      borderRadius: BorderRadius.circular(30),
                      child: Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: workspace == 'partner' ? Colors.grey : accent,
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.add,
                          color: Colors.white,
                          size: 28,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              navItem(
                2,
                Icons.track_changes_outlined,
                Icons.track_changes,
                'Goals',
              ),
              navItem(3, Icons.menu, Icons.menu, 'More'),
            ],
          ),
        ),
      ),
    );
  }

  Widget navItem(int index, IconData icon, IconData selected, String label) =>
      Expanded(
        child: InkWell(
          onTap: () => setState(() => tab = index),
          child: Semantics(
            selected: tab == index,
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  tab == index ? selected : icon,
                  size: 23,
                  color: tab == index ? accent : ink,
                ),
                const SizedBox(height: 3),
                Text(
                  label,
                  style: TextStyle(
                    fontSize: 10,
                    color: tab == index ? accent : ink,
                    fontWeight: tab == index
                        ? FontWeight.w700
                        : FontWeight.w400,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
  Widget scope() => WorkspaceSelector(
    value: workspace,
    onChanged: (value) => setState(() => workspace = value),
  );
  Widget demoLabel() => const Text(
    'DEMO DATA',
    style: TextStyle(
      fontSize: 10,
      color: muted,
      fontWeight: FontWeight.w700,
      letterSpacing: .5,
    ),
  );
  Widget privacyNote() => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Text(
      workspace == 'partner'
          ? 'No partner data has been shared.'
          : 'Shared examples only. Private finances are excluded.',
      style: const TextStyle(color: muted, fontSize: 11),
    ),
  );

  List<Widget> home(List<LedgerTransaction> tx) => [
    Row(
      children: [
        Stack(
          clipBehavior: Clip.none,
          children: [
            CircleAvatar(
              radius: 21,
              backgroundColor: const Color(0xffdcebe0),
              child: const Icon(Icons.person, color: accent),
            ),
            Positioned(
              left: 27,
              child: CircleAvatar(
                radius: 21,
                backgroundColor: const Color(0xffe9ded5),
                child: const Icon(
                  Icons.person_outline,
                  color: Color(0xff7b6659),
                ),
              ),
            ),
          ],
        ),
        const Spacer(),
        demoLabel(),
        const SizedBox(width: 8),
      ],
    ),
    const SizedBox(height: 20),
    const Text(
      'Good to see you',
      style: TextStyle(
        fontSize: 24,
        fontWeight: FontWeight.w700,
        letterSpacing: -.5,
      ),
    ),
    const SizedBox(height: 3),
    const Text(
      'Here’s your financial story together.',
      style: TextStyle(fontSize: 13, color: muted),
    ),
    const SizedBox(height: 16),
    scope(),
    if (workspace != 'me') privacyNote(),
    const SizedBox(height: 16),
    if (workspace == 'partner')
      const Empty('No partner finances to show yet.')
    else ...[
      Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Text(
                  'Net worth',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  tooltip: showBalance ? 'Hide balance' : 'Show balance',
                  onPressed: () => setState(() => showBalance = !showBalance),
                  icon: Icon(
                    showBalance
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                    size: 18,
                  ),
                ),
                const Spacer(),
                demoLabel(),
              ],
            ),
            Text(
              showBalance
                  ? (workspace == 'together' ? '₹14,67,450' : '₹2,24,550')
                  : '••••••',
              style: const TextStyle(
                fontSize: 29,
                fontWeight: FontWeight.w800,
                letterSpacing: -.8,
              ),
            ),
            const SizedBox(height: 12),
            SizedBox(
              height: 42,
              width: double.infinity,
              child: CustomPaint(painter: TrendPainter()),
            ),
            const SizedBox(height: 4),
            const Text(
              'Illustrative value and trend',
              style: TextStyle(fontSize: 11, color: muted),
            ),
          ],
        ),
      ),
      Row(
        children: [
          Expanded(
            child: summaryCard(
              Icons.arrow_upward,
              'Income',
              '₹1,50,000',
              const Color(0xffe3f6e8),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: summaryCard(
              Icons.arrow_downward,
              'Expenses',
              '₹75,000',
              const Color(0xffffe9e8),
              iconColor: Color(0xffbd4b48),
            ),
          ),
        ],
      ),
      Row(
        children: [
          Expanded(
            child: summaryCard(
              Icons.savings_outlined,
              'Savings',
              '₹75,000',
              const Color(0xffe3f6e8),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: summaryCard(
              Icons.donut_large,
              'Savings rate',
              '50%',
              const Color(0xffe3f6e8),
            ),
          ),
        ],
      ),
      const Text(
        'Example monthly figures, not calculated from activity.',
        style: TextStyle(color: muted, fontSize: 11),
      ),
      const SizedBox(height: 12),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const SectionTitle('Goals'),
          TextButton(
            onPressed: () => setState(() => tab = 2),
            child: const Text('See all ›'),
          ),
        ],
      ),
      GoalCard(
        title: workspace == 'together' ? 'Our home' : 'Emergency fund',
        current: workspace == 'together' ? 42000000 : 18000000,
        target: workspace == 'together' ? 200000000 : 30000000,
        icon: workspace == 'together'
            ? Icons.home_outlined
            : Icons.shield_outlined,
      ),
    ],
    Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        const SectionTitle('Recent activity'),
        TextButton(
          onPressed: () => setState(() => tab = 1),
          child: const Text('See all ›'),
        ),
      ],
    ),
    if (tx.isEmpty)
      const Empty('No activity to show yet.')
    else
      ...tx.take(3).map(transactionTile),
  ];
  Widget summaryCard(
    IconData icon,
    String label,
    String value,
    Color background, {
    Color iconColor = accent,
  }) => Container(
    margin: const EdgeInsets.only(bottom: 8),
    padding: const EdgeInsets.all(10),
    decoration: BoxDecoration(
      color: Colors.white,
      borderRadius: BorderRadius.circular(14),
      border: Border.all(color: const Color(0xffeeeeeb)),
    ),
    child: Row(
      children: [
        Container(
          width: 36,
          height: 36,
          decoration: BoxDecoration(
            color: background,
            borderRadius: BorderRadius.circular(11),
          ),
          child: Icon(icon, size: 20, color: iconColor),
        ),
        const SizedBox(width: 9),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                maxLines: 1,
                style: const TextStyle(fontSize: 11, color: muted),
              ),
              const SizedBox(height: 3),
              Text(
                value,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ],
    ),
  );

  List<Widget> transactions(List<LedgerTransaction> tx) {
    final visible = tx
        .where(
          (t) =>
              transactionFilter == 'All' ||
              t.kind.name == transactionFilter.toLowerCase(),
        )
        .toList();
    final groups = <String, List<LedgerTransaction>>{};
    for (final t in visible) {
      final key = '${t.date.day}/${t.date.month}/${t.date.year}';
      (groups[key] ??= []).add(t);
    }
    return [
      Row(
        children: [
          const Expanded(child: SectionTitle('Transactions')),
          demoLabel(),
        ],
      ),
      const SizedBox(height: 16),
      scope(),
      if (workspace != 'me') privacyNote(),
      const SizedBox(height: 14),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: ['All', 'Expense', 'Income', 'Transfer']
              .map(
                (f) => Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(f),
                    selected: transactionFilter == f,
                    onSelected: (_) => setState(() => transactionFilter = f),
                  ),
                ),
              )
              .toList(),
        ),
      ),
      const SizedBox(height: 20),
      const Text(
        'TRANSACTIONS · DEMO',
        style: TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: muted,
          letterSpacing: .5,
        ),
      ),
      const SizedBox(height: 8),
      if (visible.isEmpty)
        const Empty('No transactions in this view.')
      else
        ...groups.entries.expand(
          (group) => [
            Padding(
              padding: const EdgeInsets.only(top: 16, bottom: 4),
              child: Text(
                group.key,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            ...group.value.map(transactionTile),
          ],
        ),
    ];
  }

  Widget transactionTile(LedgerTransaction t) => Column(
    children: [
      ListTile(
        contentPadding: EdgeInsets.zero,
        leading: CircleAvatar(
          backgroundColor: const Color(0xffe6f3e9),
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
          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
        ),
        subtitle: Text(
          '${t.kind.name[0].toUpperCase()}${t.kind.name.substring(1)} · ${t.status == RecordStatus.verified ? 'Verified' : 'Provisional'}',
          style: const TextStyle(fontSize: 12, color: muted),
        ),
        trailing: Text(
          '${t.kind == TransactionKind.expense
              ? '−'
              : t.kind == TransactionKind.income
              ? '+'
              : ''}${money(t.amountPaise)}',
          style: TextStyle(
            fontWeight: FontWeight.w700,
            color: t.kind == TransactionKind.income ? accent : ink,
          ),
        ),
      ),
      const Divider(height: 1, color: Color(0xffeeeeeb)),
    ],
  );

  List<Widget> goals() {
    final examples = workspace == 'partner'
        ? <GoalExample>[]
        : workspace == 'together'
        ? const [
            GoalExample('Our home', 42000000, 200000000, Icons.home_outlined),
            GoalExample('Travel fund', 6000000, 30000000, Icons.flight_takeoff),
            GoalExample(
              'Future plans',
              35000000,
              100000000,
              Icons.favorite_border,
            ),
            GoalExample(
              'Emergency fund',
              30000000,
              60000000,
              Icons.shield_outlined,
            ),
          ]
        : const [
            GoalExample(
              'Emergency fund',
              18000000,
              30000000,
              Icons.shield_outlined,
            ),
            GoalExample('Travel fund', 6000000, 30000000, Icons.flight_takeoff),
          ];
    return [
      Row(
        children: [
          const Expanded(child: SectionTitle('Goals')),
          demoLabel(),
        ],
      ),
      const SizedBox(height: 14),
      scope(),
      if (workspace != 'me') privacyNote(),
      const SizedBox(height: 16),
      SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: Row(
          children: ['All', 'In progress', 'Completed']
              .map(
                (f) => Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: ChoiceChip(
                    label: Text(f),
                    selected: goalFilter == f,
                    onSelected: (_) => setState(() => goalFilter = f),
                  ),
                ),
              )
              .toList(),
        ),
      ),
      const SizedBox(height: 12),
      if (examples.isEmpty || goalFilter == 'Completed')
        const Empty('No goals to show in this view.')
      else
        ...examples.map(
          (g) => GoalCard(
            title: g.title,
            current: g.current,
            target: g.target,
            icon: g.icon,
          ),
        ),
      const SizedBox(height: 8),
      const Text(
        'Example goals. Creating goals and recording contributions are coming later.',
        style: TextStyle(color: muted, fontSize: 11),
      ),
    ];
  }

  List<Widget> more() => [
    const SectionTitle('More'),
    const SizedBox(height: 6),
    const Text('Your finances and tools', style: TextStyle(color: muted)),
    const SizedBox(height: 18),
    scope(),
    const SizedBox(height: 18),
    Panel(
      child: Column(
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(
              Icons.account_balance_wallet_outlined,
              color: accent,
            ),
            title: const Text('Accounts'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showMorePage('Accounts', accounts()),
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.pie_chart_outline, color: accent),
            title: const Text('Plan & budgets'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => showMorePage('Plan & budgets', plan()),
          ),
          const Divider(height: 1),
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const Icon(Icons.fact_check_outlined, color: accent),
            title: const Text('Statement review'),
            subtitle: const Text('Preview'),
            trailing: const Icon(Icons.chevron_right),
            onTap: reconcile,
          ),
        ],
      ),
    ),
    const Note(
      'Demo only. Accounts, sharing, SMS and statement import are not connected.',
    ),
  ];
  List<Widget> accounts() {
    final accounts = repo.accountsFor(workspace);
    return [
      const Text('Illustrative accounts', style: TextStyle(color: muted)),
      const SizedBox(height: 16),
      if (accounts.isEmpty)
        const Empty('No accounts shared in this workspace.')
      else
        ...accounts.map(
          (a) => Panel(
            child: ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(
                Icons.account_balance_outlined,
                color: accent,
              ),
              title: Text(a.name),
              subtitle: Text(
                a.visibility == Visibility.shared
                    ? 'Shared · demo'
                    : 'Private · demo',
              ),
            ),
          ),
        ),
      OutlinedButton.icon(
        onPressed: reconcile,
        icon: const Icon(Icons.fact_check_outlined),
        label: const Text('Preview statement review'),
      ),
    ];
  }

  List<Widget> plan() => workspace == 'partner'
      ? [const Empty('No partner plan has been shared.')]
      : [
          const Note('Illustrative monthly plan'),
          const SizedBox(height: 16),
          const Panel(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Spending plan',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 10),
                Text(
                  '₹12,650 left',
                  style: TextStyle(fontSize: 24, fontWeight: FontWeight.w700),
                ),
                SizedBox(height: 5),
                Text(
                  '₹42,350 of ₹55,000 planned',
                  style: TextStyle(color: muted),
                ),
                SizedBox(height: 14),
                LinearProgressIndicator(value: .77, color: accent),
              ],
            ),
          ),
        ];
}

class TrendPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final points = [0.83, .72, .76, .55, .62, .45, .49, .3, .35, .12];
    final path = Path()..moveTo(0, size.height * points.first);
    for (var i = 1; i < points.length; i++) {
      path.lineTo(
        size.width * i / (points.length - 1),
        size.height * points[i],
      );
    }
    final fill = Path.from(path)
      ..lineTo(size.width, size.height)
      ..lineTo(0, size.height)
      ..close();
    canvas.drawPath(fill, Paint()..color = const Color(0xffe2f4e6));
    canvas.drawPath(
      path,
      Paint()
        ..color = const Color(0xff2fb768)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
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
    child: Material(color: Colors.transparent, child: child),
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

class WorkspaceSelector extends StatelessWidget {
  const WorkspaceSelector({
    super.key,
    required this.value,
    required this.onChanged,
  });
  final String value;
  final ValueChanged<String> onChanged;
  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(3),
    decoration: BoxDecoration(
      color: const Color(0xffecefeb),
      borderRadius: BorderRadius.circular(30),
    ),
    child: Row(
      children: [
        for (final item in const [
          ('together', 'Together'),
          ('me', 'You'),
          ('partner', 'Partner'),
        ])
          Expanded(
            child: Semantics(
              selected: value == item.$1,
              button: true,
              child: InkWell(
                onTap: () => onChanged(item.$1),
                borderRadius: BorderRadius.circular(25),
                child: Container(
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: value == item.$1 ? accent : Colors.transparent,
                    borderRadius: BorderRadius.circular(25),
                  ),
                  child: Text(
                    item.$2,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: value == item.$1 ? Colors.white : ink,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

class GoalExample {
  const GoalExample(this.title, this.current, this.target, this.icon);
  final String title;
  final int current, target;
  final IconData icon;
}

class GoalCard extends StatelessWidget {
  const GoalCard({
    super.key,
    required this.title,
    required this.current,
    required this.target,
    required this.icon,
  });
  final String title;
  final int current, target;
  final IconData icon;
  @override
  Widget build(BuildContext context) => Panel(
    child: Row(
      children: [
        Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            color: const Color(0xffe0f0e3),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Icon(icon, color: accent),
        ),
        const SizedBox(width: 14),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                ),
              ),
              const SizedBox(height: 5),
              Text(
                '${money(current)} of ${money(target)}',
                style: const TextStyle(fontSize: 12, color: muted),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: LinearProgressIndicator(
                      value: current / target,
                      minHeight: 6,
                      borderRadius: BorderRadius.circular(8),
                      color: const Color(0xff43ae70),
                      backgroundColor: const Color(0xffe9ede9),
                    ),
                  ),
                  const SizedBox(width: 9),
                  Text(
                    '${(current * 100 / target).round()}%',
                    style: const TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    ),
  );
}
