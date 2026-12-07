import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/together_repository.dart';
import '../../../domain/couple_link.dart';
import '../../../domain/ledger.dart' show summarize;
import '../../common/amount_dialog.dart';
import '../../common/book_scope.dart';
import '../../common/notice.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';

class OnlineCoupleScreen extends ConsumerStatefulWidget {
  const OnlineCoupleScreen({super.key, required this.repository});

  final TogetherRepository repository;
  @override
  ConsumerState<OnlineCoupleScreen> createState() => _OnlineCoupleScreenState();
}

class _OnlineCoupleScreenState extends ConsumerState<OnlineCoupleScreen> {
  TogetherOverview? overview;
  TogetherRepository get repository => widget.repository;
  bool busy = true;
  String? error;

  @override
  void initState() {
    super.initState();
    overview = repository.cached;
    busy = overview == null;
    if (busy) unawaited(run(() async {}));
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      final refreshed = await repository.refresh();
      if (mounted) overview = refreshed;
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
    await repository.recordExpense(
      overview!,
      title: title,
      amountPaise: p,
      paidByMe: paidByMe,
      shareBps: share * 100,
    );
  }

  @override
  Widget build(BuildContext context) {
    final current = overview;
    final code = current?.inviteCode;
    final space = current?.workspaceId;
    final net = current?.balancePaise ?? 0;
    return SubPage(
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
                formatPairingCode(code),
                textAlign: TextAlign.center,
                style: K.h2,
              ),
            FilledButton(
              onPressed: () => run(repository.createInvite),
              child: const Text('Generate invitation'),
            ),
            if (code != null)
              TextButton(
                onPressed: () => run(() => repository.cancelInvite(code)),
                child: const Text('Cancel invitation'),
              ),
            OutlinedButton(
              onPressed: () => run(() async {
                final value = await ask('Partner invitation code', limit: 7);
                if (value == null) return;
                if (!await repository.join(value)) {
                  error = 'Invalid or expired code, or too many attempts.';
                }
              }),
              child: const Text('Join partner'),
            ),
          ] else if (current != null) ...[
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
                  await repository.settle(n, p);
                }),
                child: const Text('Record settlement'),
              ),
            FilledButton(
              onPressed: () => run(expense),
              child: const Text('Add shared expense'),
            ),
            OutlinedButton(
              onPressed: () => run(() async {
                final app = ref.read(bookControllerProvider),
                    now = DateTime.now(),
                    summary = summarize(app.ledger.transactionsFor('me'), now);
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
                await repository.publishTotals(
                  space,
                  (
                    ownerId: current.memberId,
                    month: month,
                    incomePaise: summary.incomePaise,
                    expensePaise: summary.expensePaise,
                  ),
                  replace: current.summaries.any(
                    (total) =>
                        total.ownerId == current.memberId &&
                        total.month == month,
                  ),
                );
              }),
              child: const Text('Share personal monthly totals'),
            ),
            for (final s in current.summaries)
              ListTile(
                title: Text(
                  '${s.ownerId == current.memberId ? 'Your' : 'Partner'} totals · ${s.month}',
                ),
                subtitle: Text(
                  'Income ${money(s.incomePaise)} · Spending ${money(s.expensePaise)}',
                ),
                trailing: s.ownerId != current.memberId
                    ? null
                    : IconButton(
                        tooltip: 'Stop sharing totals',
                        icon: const Icon(Icons.visibility_off_outlined),
                        onPressed: () =>
                            run(() => repository.removeTotals(space, s.month)),
                      ),
              ),
            for (final t in current.expenses)
              ListTile(
                title: Text(t.title),
                trailing: Text(money(t.amountPaise, showPaise: true)),
              ),
            OutlinedButton(
              onPressed: () => run(() async {
                final title = await ask('Shared goal');
                if (title == null || !context.mounted) return;
                final p = await amountDialog(context, 'Target amount');
                if (p != null) {
                  await repository.addGoal(space, title, p);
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
                  await repository.addBudget(space, title, limit);
                }
              }),
              child: const Text('Add shared budget'),
            ),
            for (final b in current.budgets)
              ListTile(
                title: Text(b.title),
                subtitle: Text(
                  'Household spending · ${money(current.spendingIn(DateTime.now()))} of ${money(b.limitPaise)}',
                ),
              ),
            for (final g in current.goals)
              ListTile(
                title: Text(g.title),
                subtitle: Text(
                  '${money(g.savedPaise)} of ${money(g.targetPaise)}',
                ),
                onTap: () => run(() async {
                  final p = await amountDialog(
                    context,
                    'Contribution',
                    maximum: g.targetPaise - g.savedPaise,
                  );
                  if (p != null) {
                    await repository.contribute(g.id, p);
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
                if (ok == true) await repository.leave();
              }),
              child: const Text('Leave shared space'),
            ),
          ],
        ],
      ],
    );
  }
}
