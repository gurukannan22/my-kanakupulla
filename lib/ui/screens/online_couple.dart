import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../domain/couple_link.dart';
import '../../domain/ledger.dart' show summarize;
import '../../app_state.dart';
import '../theme.dart';
import '../widgets.dart';
import 'record_editor.dart';

class _OnlineCoupleCache {
  _OnlineCoupleCache({
    required this.userId,
    required this.space,
    required this.partner,
    required this.code,
    required this.summaries,
    required this.transactions,
    required this.budgets,
    required this.goals,
    required this.accounts,
    required this.settlements,
  });

  final String userId;
  final String? space, partner, code;
  final List<Map<String, dynamic>> summaries,
      transactions,
      budgets,
      goals,
      accounts,
      settlements;
}

class OnlineCoupleScreen extends StatefulWidget {
  const OnlineCoupleScreen({super.key});
  @override
  State<OnlineCoupleScreen> createState() => _OnlineCoupleScreenState();
}

class _OnlineCoupleScreenState extends State<OnlineCoupleScreen> {
  static _OnlineCoupleCache? _cache;

  final db = Supabase.instance.client;
  bool busy = true;
  String? error, space, partner, code;
  List<Map<String, dynamic>> summaries = [],
      transactions = [],
      budgets = [],
      goals = [],
      accounts = [],
      settlements = [];
  @override
  void initState() {
    super.initState();
    final uid = db.auth.currentUser?.id;
    final cached = _cache;
    if (uid != null && cached != null && cached.userId == uid) {
      space = cached.space;
      partner = cached.partner;
      code = cached.code;
      summaries = cached.summaries;
      transactions = cached.transactions;
      budgets = cached.budgets;
      goals = cached.goals;
      accounts = cached.accounts;
      settlements = cached.settlements;
      busy = false;
    } else {
      run(() async {}, forceRefresh: true);
    }
  }

  Future<void> refresh() async {
    final w = await db
        .from('workspaces')
        .select('id,couple_link_id')
        .eq('kind', 'together')
        .maybeSingle();
    space = w?['id'];
    code = null;
    partner = null;
    summaries = [];
    budgets = [];
    transactions = [];
    settlements = [];
    goals = [];
    accounts = [];
    if (w == null) {
      final row = await db
          .from('pairing_invites')
          .select('code,expires_at')
          .maybeSingle();
      if (row != null &&
          DateTime.parse(row['expires_at']).isAfter(DateTime.now())) {
        code = row['code'];
      }
      _saveCache();
      return;
    }
    final link = await db
        .from('couple_links')
        .select('user_a,user_b')
        .eq('id', w['couple_link_id'])
        .single();
    partner = link['user_a'] == db.auth.currentUser!.id
        ? link['user_b']
        : link['user_a'];
    final results = await Future.wait<List<Map<String, dynamic>>>([
      db
          .from('accounts')
          .select('id,name,kind')
          .eq('workspace_id', space!)
          .eq('visibility', 'shared'),
      db.from('goals').select().eq('workspace_id', space!),
      db
          .from('shared_month_totals')
          .select()
          .eq('workspace_id', space!)
          .order('month_start', ascending: false),
      db.from('shared_budgets').select().eq('workspace_id', space!),
      pages(
        (offset, end) => db
            .from('transactions')
            .select(
              'id,title,occurred_on,owner_id,paid_by,owner_share_bps,postings(amount_paise)',
            )
            .eq('workspace_id', space!)
            .eq('visibility', 'shared')
            .eq('kind', 'expense')
            .order('occurred_on', ascending: false)
            .order('id')
            .range(offset, end),
      ),
      pages(
        (offset, end) => db
            .from('settlements')
            .select('id,payer_id,amount_paise')
            .eq('workspace_id', space!)
            .order('id')
            .range(offset, end),
      ),
    ]);
    accounts = results[0];
    goals = results[1];
    summaries = results[2];
    budgets = results[3];
    transactions = results[4];
    settlements = results[5];
    _saveCache();
  }

  void _saveCache() {
    final uid = db.auth.currentUser?.id;
    if (uid == null) return;
    _cache = _OnlineCoupleCache(
      userId: uid,
      space: space,
      partner: partner,
      code: code,
      summaries: List.unmodifiable(summaries),
      transactions: List.unmodifiable(transactions),
      budgets: List.unmodifiable(budgets),
      goals: List.unmodifiable(goals),
      accounts: List.unmodifiable(accounts),
      settlements: List.unmodifiable(settlements),
    );
  }

  Future<List<Map<String, dynamic>>> pages(
    Future<List<Map<String, dynamic>>> Function(int, int) fetch,
  ) async {
    final result = <Map<String, dynamic>>[];
    while (mounted) {
      final page = await fetch(result.length, result.length + 199);
      result.addAll(page);
      if (page.length < 200) break;
    }
    return result;
  }

  Future<void> run(
    Future<void> Function() action, {
    bool forceRefresh = false,
  }) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      _cache = null;
      if (mounted || forceRefresh) await refresh();
    } catch (_) {
      error = 'Could not update the shared space. Refresh to check the latest records.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> ask(String label, {int limit = 80}) async {
    var text = '';
    return showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(label),
        content: TextField(
          autofocus: true,
          maxLength: limit,
          onChanged: (v) => text = v.trim(),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              if (text.isNotEmpty) Navigator.pop(ctx, text);
            },
            child: const Text('Continue'),
          ),
        ],
      ),
    );
  }

  int amount(Map<String, dynamic> t) => (t['postings'] as List).fold<int>(
    0,
    (s, p) => s + (p['amount_paise'] as int).clamp(0, 1 << 60),
  );
  int get net {
    final me = db.auth.currentUser!.id;
    var n = 0;
    for (final t in transactions) {
      final p = amount(t);
      final ownerShare =
          (p * (t['owner_share_bps'] as int? ?? 5000) + 5000) ~/ 10000;
      final share = t['owner_id'] == me ? ownerShare : p - ownerShare;
      n += t['paid_by'] == me ? p - share : -share;
    }
    for (final s in settlements) {
      n += (s['amount_paise'] as int) * (s['payer_id'] == me ? 1 : -1);
    }
    return n;
  }

  Future<void> expense() async {
    final title = await ask('Shared expense');
    if (title == null || !mounted) return;
    final p = await amountDialog(context, 'Full expense amount');
    if (p == null || !mounted) return;
    var paidByMe = true, share = 50;
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: const Text('Split this expense'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SwitchListTile(
                title: Text(paidByMe ? 'Paid by you' : 'Paid by partner'),
                value: paidByMe,
                onChanged: (v) => set(() => paidByMe = v),
              ),
              Text('Your share $share%'),
              Slider(
                min: 0,
                max: 100,
                divisions: 100,
                value: share.toDouble(),
                onChanged: (v) => set(() => share = v.round()),
              ),
              Text('Shared with your partner: title, amount, payer and split.'),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Share expense'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || !mounted) return;
    final wallets = accounts.where((a) => a['kind'] == 'asset').toList();
    final wallet =
        wallets.firstOrNull ??
        await db
            .from('accounts')
            .insert({
              'workspace_id': space,
              'name': 'Shared cash',
              'kind': 'asset',
              'visibility': 'shared',
              'icon': 'cash',
            })
            .select()
            .single();
    final expense =
        accounts.where((a) => a['kind'] == 'expense').firstOrNull ??
        await db
            .from('accounts')
            .insert({
              'workspace_id': space,
              'name': 'Shared expenses',
              'kind': 'expense',
              'visibility': 'shared',
              'icon': 'expense',
            })
            .select()
            .single();
    await db.rpc(
      'record_transaction',
      params: {
        'p_workspace_id': space,
        'p_title': title,
        'p_kind': 'expense',
        'p_postings': [
          {'account_id': wallet['id'], 'amount_paise': -p},
          {'account_id': expense['id'], 'amount_paise': p},
        ],
        'p_visibility': 'shared',
        'p_paid_by': paidByMe ? db.auth.currentUser!.id : partner,
        'p_owner_share_bps': share * 100,
        'p_status': 'verified',
      },
    );
  }

  @override
  Widget build(BuildContext context) => SubPage(
    eyebrow: 'Together',
    title: 'Shared space',
    children: [
      if (busy)
        const LinearProgressIndicator()
      else ...[
        if (error != null) Notice(error!),
        OutlinedButton.icon(
          onPressed: () => run(() async {}),
          icon: const Icon(Icons.refresh),
          label: const Text('Refresh'),
        ),
        if (space == null) ...[
          if (code != null)
            SelectableText(
              formatPairingCode(code!),
              textAlign: TextAlign.center,
              style: K.h2,
            ),
          FilledButton(
            onPressed: () => run(() async {
              await db.rpc('create_pairing_invite');
            }),
            child: const Text('Generate invitation'),
          ),
          if (code != null)
            TextButton(
              onPressed: () => run(() async {
                await db.from('pairing_invites').delete().eq('code', code!);
              }),
              child: const Text('Cancel invitation'),
            ),
          OutlinedButton(
            onPressed: () => run(() async {
              final value = await ask('Partner invitation code', limit: 7);
              if (value == null) return;
              final id = await db.rpc(
                'join_couple_limited',
                params: {'p_code': value},
              );
              if (id == null) {
                error = 'Invalid or expired code, or too many attempts.';
              }
            }),
            child: const Text('Join partner'),
          ),
        ] else ...[
          Text(
            net == 0
                ? 'All settled'
                : net > 0
                ? 'Partner owes you ${money(net, showPaise: true)}'
                : 'You owe ${money(-net, showPaise: true)}',
            style: K.h3,
          ),
          if (net != 0)
            OutlinedButton(
              onPressed: () => run(() async {
                final n = net;
                final p = await amountDialog(
                  context,
                  'Payment received or sent',
                  maximum: n.abs(),
                );
                if (p == null) return;
                await db.rpc(
                  'settle_shared',
                  params: {'p_expected': n, 'p_amount': p},
                );
              }),
              child: const Text('Record settlement'),
            ),
          FilledButton(
            onPressed: () => run(expense),
            child: const Text('Add shared expense'),
          ),
          OutlinedButton(
            onPressed: () => run(() async {
              final app = AppScope.of(context),
                  now = DateTime.now(),
                  summary = summarize(app.repo.transactionsFor('me'), now);
              final month = DateTime(
                now.year,
                now.month,
              ).toIso8601String().substring(0, 10);
              final ok = await showDialog<bool>(
                context: context,
                builder: (ctx) => AlertDialog(
                  title: const Text('Share monthly totals?'),
                  content: Text(
                    '${monthYear(now)} income ${money(summary.incomePaise)} and spending ${money(summary.expensePaise)} will be shared with your partner as monthly totals.',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(ctx, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(ctx, true),
                      child: const Text('Share totals'),
                    ),
                  ],
                ),
              );
              if (ok != true) return;
              final existing = summaries.any(
                (s) =>
                    s['owner_id'] == db.auth.currentUser!.id &&
                    s['month_start'] == month,
              );
              final values = {
                'income_paise': summary.incomePaise,
                'expense_paise': summary.expensePaise,
              };
              if (existing) {
                await db
                    .from('shared_month_totals')
                    .update(values)
                    .eq('workspace_id', space!)
                    .eq('owner_id', db.auth.currentUser!.id)
                    .eq('month_start', month);
              } else {
                await db.from('shared_month_totals').insert({
                  ...values,
                  'workspace_id': space,
                  'month_start': month,
                });
              }
            }),
            child: const Text('Share personal monthly totals'),
          ),
          for (final s in summaries)
            ListTile(
              title: Text(
                '${s['owner_id'] == db.auth.currentUser!.id ? 'Your' : 'Partner'} totals · ${s['month_start']}',
              ),
              subtitle: Text(
                'Income ${money(s['income_paise'])} · Spending ${money(s['expense_paise'])}',
              ),
              trailing: s['owner_id'] != db.auth.currentUser!.id
                  ? null
                  : IconButton(
                      tooltip: 'Stop sharing totals',
                      icon: const Icon(Icons.visibility_off_outlined),
                      onPressed: () => run(() async {
                        await db
                            .from('shared_month_totals')
                            .delete()
                            .eq('workspace_id', space!)
                            .eq('owner_id', db.auth.currentUser!.id)
                            .eq('month_start', s['month_start']);
                      }),
                    ),
            ),
          for (final t in transactions)
            ListTile(
              title: Text(t['title']),
              trailing: Text(money(amount(t), showPaise: true)),
            ),
          OutlinedButton(
            onPressed: () => run(() async {
              final title = await ask('Shared goal');
              if (title == null || !context.mounted) return;
              final p = await amountDialog(context, 'Target amount');
              if (p != null) {
                await db.from('goals').insert({
                  'workspace_id': space,
                  'title': title,
                  'target_paise': p,
                });
              }
            }),
            child: const Text('Add shared goal'),
          ),
          OutlinedButton(
            onPressed: () => run(() async {
              final title = await ask('Shared monthly budget');
              if (title == null || !context.mounted) return;
              final limit = await amountDialog(
                context,
                'Monthly household limit',
              );
              if (limit != null) {
                await db.from('shared_budgets').insert({
                  'title': title,
                  'workspace_id': space,
                  'limit_paise': limit,
                });
              }
            }),
            child: const Text('Add shared budget'),
          ),
          for (final b in budgets)
            ListTile(
              title: Text(b['title']),
              subtitle: Text(
                'Household spending · ${money(transactions.where((t) => DateUtils.isSameMonth(DateTime.parse(t['occurred_on']), DateTime.now())).fold<int>(0, (s, t) => s + amount(t)))} of ${money(b['limit_paise'])}',
              ),
            ),
          for (final g in goals)
            ListTile(
              title: Text(g['title']),
              subtitle: Text(
                '${money(g['saved_paise'])} of ${money(g['target_paise'])}',
              ),
              onTap: () => run(() async {
                final p = await amountDialog(
                  context,
                  'Contribution',
                  maximum: g['target_paise'] - g['saved_paise'],
                );
                if (p != null) {
                  await db.rpc(
                    'contribute_shared_goal',
                    params: {'p_goal': g['id'], 'p_amount': p},
                  );
                }
              }),
            ),
          TextButton(
            onPressed: () => run(() async {
              final ok = await showDialog<bool>(
                context: context,
                builder: (c) => AlertDialog(
                  title: const Text(
                    'Close this shared space for both partners?',
                  ),
                  actions: [
                    TextButton(
                      onPressed: () => Navigator.pop(c, false),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.pop(c, true),
                      child: const Text('Leave'),
                    ),
                  ],
                ),
              );
              if (ok == true) await db.rpc('leave_couple');
            }),
            child: const Text('Leave shared space'),
          ),
        ],
      ],
    ],
  );
}
