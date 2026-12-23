import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/together_repository.dart';
import '../../../domain/couple_link.dart';
import '../../../domain/ledger.dart' show summarize;
import '../../../domain/list_split_engine.dart' show ListMember;
import '../../../domain/lists.dart';
import '../../../domain/shared_finances.dart';
import '../../common/adaptive_pair.dart';
import '../../common/amount_dialog.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/eyebrow.dart';
import '../../common/full_date.dart';
import '../../common/icon_square.dart';
import '../../common/confirm_removal.dart';
import '../../common/k_badge.dart';
import '../../common/k_card.dart';
import '../../common/k_progress.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/money_label.dart';
import '../../common/notice.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../theme.dart';
import '../lists/lists_screen.dart';
import 'shared_amount_form.dart';
import '../../common/animated_money.dart';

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
  bool _togetherListsReady = false;
  String? _migrationNotice;

  @override
  void initState() {
    super.initState();
    overview = repository.cached;
    busy = overview == null;
    if (busy || repository is TogetherListsGateway) {
      unawaited(run(() async {}));
    }
  }

  Future<void> _syncTogetherLists(TogetherOverview? next) async {
    final repo = repository;
    if (repo is! TogetherListsGateway || !mounted) return;
    final gateway = repo as TogetherListsGateway;
    final app = ref.read(bookControllerProvider);
    final space = next?.workspaceId;
    if (space == null) {
      app.setOnlineTogetherLinked(linked: false);
      app.onSyncTogetherLists = null;
      _togetherListsReady = false;
      _migrationNotice = null;
      return;
    }
    app.setOnlineTogetherLinked(linked: true);
    app.onSyncTogetherLists = (snap) => gateway.pushTogetherLists(space, snap);
    final remoteLists = await gateway.fetchTogetherLists(space);
    app.replaceTogetherLists(remoteLists);
    if (next!.expenses.isNotEmpty || next.repayments.isNotEmpty) {
      final result = app.migrateLegacyTogetherSplits(
        myUserId: next.memberId,
        myName: app.ownName ?? ListMember.unnamedMe,
        partnerUserId: next.partnerId ?? 'partner',
        partnerName: next.partnerName ?? 'Partner',
        expenses: next.expenses,
        repayments: next.repayments,
        expectedLegacyBalancePaise: next.balancePaise,
      );
      if (result.migrated) {
        await gateway.pushTogetherLists(space, app.togetherListsSnapshot);
        _togetherListsReady = true;
        _migrationNotice = null;
      } else {
        _togetherListsReady = false;
        _migrationNotice = result.error;
      }
    } else {
      _togetherListsReady = true;
      _migrationNotice = null;
    }
  }

  Future<void> run(Future<void> Function() action) async {
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      final refreshed = await repository.refresh();
      await _syncTogetherLists(refreshed);
      if (mounted) overview = refreshed;
    } on TogetherFailure catch (failure) {
      error = failure.message;
      try {
        final refreshed = await repository.refresh();
        if (mounted) overview = refreshed;
      } catch (_) {}
    } catch (_) {
      error = 'Could not update the shared space. Pull down or tap Refresh to try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<String?> _askPartnerCode() async {
    var input = '';
    var validation = '';
    return showSnappyDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, set) {
          void submit() {
            final normalized = normalizePairingCode(input);
            if (normalized == null) {
              set(() {
                validation = 'Enter a 6-character code like ABC-234 (no 0, O, 1, I, or L).';
              });
              return;
            }
            Navigator.pop(ctx, normalized);
          }

          return AlertDialog(
            scrollable: true,
            insetPadding: const EdgeInsets.symmetric(
              horizontal: 18,
              vertical: 20,
            ),
            title: const Text('Join partner'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Enter the 6-character invitation code from your partner.',
                  style: K.body,
                ),
                const SizedBox(height: 12),
                TextField(
                  autofocus: true,
                  maxLength: 12,
                  textCapitalization: TextCapitalization.characters,
                  textInputAction: TextInputAction.done,
                  onSubmitted: (_) => submit(),
                  onChanged: (v) {
                    input = v;
                    if (validation.isNotEmpty) set(() => validation = '');
                  },
                  decoration: InputDecoration(
                    labelText: 'Invitation code',
                    hintText: 'ABC-234',
                    counterText: '',
                    errorText: validation.isEmpty ? null : validation,
                    errorMaxLines: 3,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('Cancel'),
              ),
              FilledButton(onPressed: submit, child: const Text('Join')),
            ],
          );
        },
      ),
    );
  }

  Future<void> _joinPartner() async {
    final code = await _askPartnerCode();
    if (code == null || !mounted) return;
    await run(() async {
      final joined = await repository.join(code);
      if (!joined) {
        throw const TogetherFailure(
          'Invalid or expired code, or too many attempts. Ask your partner for a fresh code.',
        );
      }
    });
  }

  Future<void> _settleBalance(int net) async {
    final amount = await amountDialog(
      context,
      net > 0 ? 'Payment received from partner' : 'Payment sent to partner',
      maximum: net.abs(),
      initial: net.abs(),
    );
    if (amount == null || !mounted) return;
    await run(() => repository.settle(net, amount));
  }

  Future<void> _addExpense() async {
    final current = overview;
    if (current == null) return;
    final entry = await showSharedAmountForm(context, SharedEntry.expense);
    if (entry == null || !mounted) return;
    await run(
      () => repository.recordExpense(
        current,
        title: entry.name,
        amountPaise: entry.paise,
        paidByMe: entry.paidByMe,
        shareBps: entry.shareBps,
      ),
    );
  }

  Future<void> _shareTotals(TogetherOverview current) async {
    final space = current.workspaceId;
    if (space == null) return;
    final app = ref.read(bookControllerProvider);
    final now = DateTime.now();
    final summary = summarize(app.ledger.transactionsFor('me'), now);
    final month = DateTime(
      now.year,
      now.month,
    ).toIso8601String().substring(0, 10);
    final replacing = current.summaries.any(
      (total) => total.ownerId == current.memberId && total.month == month,
    );
    final ok = await showSnappyDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: Text(
          replacing ? 'Update monthly totals?' : 'Share monthly totals?',
        ),
        content: Text(
          '${monthYear(now)} income ${money(summary.incomePaise)} and spending ${money(summary.expensePaise)} will be shared with your partner as monthly totals only.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(replacing ? 'Update totals' : 'Share totals'),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    await run(
      () => repository.publishTotals(space, (
        ownerId: current.memberId,
        month: month,
        incomePaise: summary.incomePaise,
        expensePaise: summary.expensePaise,
      ), replace: replacing),
    );
  }

  Future<void> _addBudget(String space) async {
    final entry = await showSharedAmountForm(context, SharedEntry.budget);
    if (entry == null || !mounted) return;
    await run(() => repository.addBudget(space, entry.name, entry.paise));
  }

  Future<void> _addGoal(String space) async {
    final entry = await showSharedAmountForm(context, SharedEntry.goal);
    if (entry == null || !mounted) return;
    await run(() => repository.addGoal(space, entry.name, entry.paise));
  }

  Future<void> _editBudget(SharedBudget budget) async {
    final entry = await showSharedAmountForm(
      context,
      SharedEntry.budget,
      edit: (
        name: budget.title,
        paise: budget.limitPaise,
        minPaise: 1,
        onDelete: () => unawaited(_deleteBudget(budget)),
      ),
    );
    if (entry == null || !mounted) return;
    await run(
      () => repository.updateBudget(budget.id, entry.name, entry.paise),
    );
  }

  Future<void> _deleteBudget(SharedBudget budget) async {
    if (!await confirmRemoval(
          context,
          title: 'Delete ${budget.title}?',
          message: 'It is removed for both of you. Shared expenses stay.',
        ) ||
        !mounted) {
      return;
    }
    await run(() => repository.removeBudget(budget.id));
  }

  Future<void> _editGoal(SharedGoal goal) async {
    final entry = await showSharedAmountForm(
      context,
      SharedEntry.goal,
      edit: (
        name: goal.title,
        paise: goal.targetPaise,
        minPaise: goal.savedPaise < 1 ? 1 : goal.savedPaise,
        onDelete: () => unawaited(_deleteGoal(goal)),
      ),
    );
    if (entry == null || !mounted) return;
    await run(() => repository.updateGoal(goal.id, entry.name, entry.paise));
  }

  Future<void> _deleteGoal(SharedGoal goal) async {
    if (!await confirmRemoval(
          context,
          title: 'Delete ${goal.title}?',
          message: goal.savedPaise > 0
              ? 'It is removed for both of you, with the '
                    '${money(goal.savedPaise)} progress you added.'
              : 'It is removed for both of you.',
        ) ||
        !mounted) {
      return;
    }
    await run(() => repository.removeGoal(goal.id));
  }

  Future<void> _contribute(SharedGoal goal) async {
    final remaining = goal.targetPaise - goal.savedPaise;
    if (remaining <= 0) return;
    final amount = await amountDialog(
      context,
      'Contribute to ${goal.title}',
      maximum: remaining,
    );
    if (amount == null || !mounted) return;
    await run(() => repository.contribute(goal.id, amount));
  }

  Future<void> _leaveSpace(String partnerLabel) async {
    final ok = await showSnappyDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        scrollable: true,
        title: const Text('Leave shared space?'),
        content: Text(
          'Closing this shared space stops sharing for both you and $partnerLabel. Your personal book stays intact.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: K.destructive),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (ok == true && mounted) await run(repository.leave);
  }

  Future<void> _copyInvite(String formattedCode) async {
    await Clipboard.setData(ClipboardData(text: formattedCode));
    if (!mounted) return;
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Invitation code copied')));
  }

  String _formatMonth(String isoMonth) {
    final parsed = DateTime.tryParse(isoMonth);
    return parsed == null ? isoMonth : monthYear(parsed);
  }

  String _expiryLabel(DateTime? expiresAt) {
    if (expiresAt == null) return 'Expires in 10 minutes';
    final minutes = expiresAt.difference(DateTime.now()).inMinutes;
    if (minutes <= 1) return 'Expires in under a minute';
    return 'Expires in $minutes minutes';
  }

  Widget _buildSolo(TogetherOverview? current) {
    final code = current?.inviteCode;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (code != null) ...[
          KCard(
            color: K.navy,
            borderColor: K.border,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    const Eyebrow('INVITATION CODE'),
                    KBadge('Active', tone: K.badgeAmber),
                  ],
                ),
                const SizedBox(height: 14),
                SelectableText(
                  formatPairingCode(code),
                  textAlign: TextAlign.center,
                  style: K.h1.copyWith(letterSpacing: 3),
                ),
                const SizedBox(height: 8),
                Text(
                  'One-time use · ${_expiryLabel(current?.inviteExpiresAt)}',
                  textAlign: TextAlign.center,
                  style: K.small,
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  alignment: WrapAlignment.center,
                  children: [
                    FilledButton.icon(
                      onPressed: busy
                          ? null
                          : () => _copyInvite(formatPairingCode(code)),
                      icon: const Icon(Icons.copy_rounded, size: 18),
                      label: const Text('Copy code'),
                    ),
                    OutlinedButton.icon(
                      onPressed: busy
                          ? null
                          : () => run(repository.createInvite),
                      icon: const Icon(Icons.refresh_rounded, size: 18),
                      label: const Text('New code'),
                    ),
                    TextButton(
                      onPressed: busy
                          ? null
                          : () => run(() => repository.cancelInvite(code)),
                      child: const Text('Cancel invitation'),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          KCard(
            borderColor: K.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Have a code from your partner instead?', style: K.h3),
                const SizedBox(height: 6),
                Text(
                  'Joining replaces your pending invite and opens your shared space.',
                  style: K.body,
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    OutlinedButton.icon(
                      onPressed: busy ? null : _joinPartner,
                      icon: const Icon(Icons.vpn_key_outlined, size: 18),
                      label: const Text('Join partner'),
                    ),
                    TextButton.icon(
                      onPressed: busy ? null : () => run(() async {}),
                      icon: const Icon(Icons.sync_rounded, size: 18),
                      label: const Text('Check status'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ] else ...[
          KCard(
            borderColor: K.border,
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    IconSquare(
                      Icons.people_outline_rounded,
                      size: 46,
                      tone: K.blue,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('Link with a partner', style: K.h2),
                          const SizedBox(height: 4),
                          Text(
                            'Pair once to split expenses, track joint budgets, and save toward shared goals.',
                            style: K.body,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                FilledButton.icon(
                  onPressed: busy ? null : () => run(repository.createInvite),
                  icon: const Icon(Icons.qr_code_2_rounded, size: 20),
                  label: const Text('Generate invitation'),
                ),
                const SizedBox(height: 10),
                OutlinedButton.icon(
                  onPressed: busy ? null : _joinPartner,
                  icon: const Icon(Icons.vpn_key_outlined, size: 18),
                  label: const Text('Join partner'),
                ),
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
        MenuGroup(
          title: 'What gets shared',
          borderColor: K.border,
          children: [
            MenuRow(
              icon: Icons.receipt_long_outlined,
              tone: K.peach,
              title: 'Shared expenses & settlements',
              subtitle: 'Split bills and track who owes whom.',
            ),
            MenuRow(
              icon: Icons.calendar_month_outlined,
              tone: K.blue,
              title: 'Monthly totals (optional)',
              subtitle: 'Share aggregate income and spending totals only.',
            ),
            MenuRow(
              icon: Icons.flag_outlined,
              tone: K.sage,
              title: 'Joint budgets & goals',
              subtitle: 'Plan household limits and shared savings targets.',
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildLinked(TogetherOverview current, String space) {
    final app = ref.watch(bookStateProvider).controller;
    final togetherLists = app.listsFor('together');
    final togetherSplitLists = togetherLists
        .where((l) => l.isSplit && !l.isArchived)
        .toList();
    final net = _togetherListsReady
        ? app.togetherSplitNetPaise
        : current.balancePaise;
    final partnerName = current.partnerName?.trim();
    final partnerLabel = (partnerName == null || partnerName.isEmpty)
        ? 'Partner'
        : partnerName;
    final now = DateTime.now();
    final monthlySpent = current.spendingIn(now);
    final partnerInitial = partnerLabel[0].toUpperCase();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (_migrationNotice != null) ...[
          Notice(_migrationNotice!, tone: K.noticeWarn),
          const SizedBox(height: 12),
        ],
        KCard(
          borderColor: K.border,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              CircleAvatar(
                radius: 20,
                backgroundColor: K.blue.bg,
                child: Text(
                  partnerInitial,
                  style: TextStyle(
                    color: K.blue.fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        Text('With $partnerLabel', style: K.h3),
                        KBadge('Linked', tone: K.badgeGreen),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      current.linkedAt == null
                          ? 'Shared household space'
                          : 'Linked since ${fullDate(current.linkedAt!)}',
                      style: K.small,
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Refresh shared space',
                onPressed: busy ? null : () => run(() async {}),
                icon: const Icon(Icons.refresh_rounded, size: 20),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        KCard(
          color: K.navy,
          borderColor: K.border,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('SHARED BALANCE'),
              const SizedBox(height: 8),
              Text(
                net == 0
                    ? 'All settled'
                    : net > 0
                    ? '$partnerLabel owes you'
                    : 'You owe $partnerLabel',
                style: K.h3.copyWith(
                  color: net == 0
                      ? K.text
                      : net > 0
                      ? K.positive
                      : K.expense,
                ),
              ),
              const SizedBox(height: 4),
              AnimatedMoney(
                net.abs(),
                format: (p) => money(p, showPaise: true),
                style: K.h1.copyWith(
                  color: net == 0
                      ? K.text
                      : net > 0
                      ? K.positive
                      : K.expense,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                net == 0
                    ? 'No pending settlement between you and $partnerLabel.'
                    : 'Recording a settlement updates this balance without altering budgets.',
                style: K.small,
              ),
              if (_togetherListsReady) ...[
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: () => pushPage(
                    context,
                    const ListsScreen(
                      initialVisibility: ListVisibility.together,
                    ),
                  ),
                  icon: const Icon(Icons.checklist_rounded, size: 18),
                  label: const Text('Open Shared Split Lists'),
                ),
              ] else if (net != 0) ...[
                const SizedBox(height: 14),
                FilledButton.icon(
                  onPressed: busy ? null : () => _settleBalance(net),
                  icon: const Icon(Icons.handshake_outlined, size: 18),
                  label: const Text('Record settlement'),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (_togetherListsReady)
              FilledButton.icon(
                onPressed: () => pushPage(
                  context,
                  const ListsScreen(initialVisibility: ListVisibility.together),
                ),
                icon: const Icon(Icons.checklist_rounded, size: 18),
                label: const Text('Shared split lists'),
              )
            else
              FilledButton.icon(
                onPressed: busy ? null : _addExpense,
                icon: const Icon(Icons.add_rounded, size: 18),
                label: const Text('Add shared expense'),
              ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _shareTotals(current),
              icon: const Icon(Icons.bar_chart_rounded, size: 18),
              label: const Text('Share personal monthly totals'),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _addBudget(space),
              icon: const Icon(Icons.pie_chart_outline_rounded, size: 18),
              label: const Text('Add shared budget'),
            ),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _addGoal(space),
              icon: const Icon(Icons.flag_outlined, size: 18),
              label: const Text('Add shared goal'),
            ),
          ],
        ),
        const SizedBox(height: 22),
        const SectionTitle(
          'Monthly totals',
          subtitle: 'Aggregate income and spending shared by each partner',
        ),
        const SizedBox(height: 10),
        if (current.summaries.isEmpty)
          KCard(
            borderColor: K.border,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('No monthly totals shared yet', style: K.bodyStrong),
                const SizedBox(height: 4),
                Text(
                  'Share your ${monthYear(now)} totals when you are ready to compare.',
                  style: K.small,
                ),
              ],
            ),
          )
        else
          for (final s in current.summaries) ...[
            KCard(
              borderColor: K.border,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          '${s.ownerId == current.memberId ? 'Your' : '$partnerLabel\'s'} totals · ${_formatMonth(s.month)}',
                          style: K.bodyStrong,
                        ),
                      ),
                      if (s.ownerId == current.memberId)
                        IconButton(
                          tooltip: 'Stop sharing totals',
                          visualDensity: VisualDensity.compact,
                          onPressed: busy
                              ? null
                              : () => run(
                                  () => repository.removeTotals(space, s.month),
                                ),
                          icon: const Icon(
                            Icons.visibility_off_outlined,
                            size: 19,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  AdaptivePair(
                    primary: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Income', style: K.small),
                        MoneyLabel(
                          money(s.incomePaise),
                          style: K.amount.copyWith(color: K.income),
                        ),
                      ],
                    ),
                    secondary: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Spending', style: K.small),
                        MoneyLabel(
                          money(s.expensePaise),
                          style: K.amount.copyWith(color: K.expense),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 16),
        SectionTitle(
          'Shared budgets',
          subtitle: '${monthYear(now)} shared household spending',
        ),
        const SizedBox(height: 10),
        if (current.budgets.isEmpty)
          KCard(
            borderColor: K.border,
            child: Text(
              'No shared budgets yet. Add one to watch joint spending this month.',
              style: K.small,
            ),
          )
        else
          for (final b in current.budgets) ...[
            Builder(
              builder: (context) {
                final ratio = b.limitPaise <= 0
                    ? 1.0
                    : (monthlySpent / b.limitPaise).clamp(0.0, 1.0);
                final over = monthlySpent > b.limitPaise;
                return KCard(
                  borderColor: K.border,
                  onTap: busy ? null : () => _editBudget(b),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 6,
                        children: [
                          Text(b.title, style: K.bodyStrong),
                          KBadge(
                            over
                                ? 'Over ${money(monthlySpent - b.limitPaise)}'
                                : '${money(b.limitPaise - monthlySpent)} left',
                            tone: over ? K.badgeRed : K.badgeGreen,
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${money(monthlySpent)} of ${money(b.limitPaise)}',
                        style: K.small,
                      ),
                      const SizedBox(height: 10),
                      KProgress(ratio, fill: over ? K.destructive : K.positive),
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 16),
        const SectionTitle(
          'Shared goals',
          subtitle: 'Save together and track progress toward shared targets',
        ),
        const SizedBox(height: 10),
        if (current.goals.isEmpty)
          KCard(
            borderColor: K.border,
            child: Text(
              'No shared goals yet. Add one to save together.',
              style: K.small,
            ),
          )
        else
          for (final g in current.goals) ...[
            Builder(
              builder: (context) {
                final remaining = g.targetPaise - g.savedPaise;
                final reached = remaining <= 0;
                final ratio = g.targetPaise <= 0
                    ? 1.0
                    : (g.savedPaise / g.targetPaise).clamp(0.0, 1.0);
                return KCard(
                  borderColor: K.border,
                  onTap: busy || reached ? null : () => _contribute(g),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Expanded(child: Text(g.title, style: K.bodyStrong)),
                          const SizedBox(width: 8),
                          KBadge(
                            reached ? 'Reached' : '${(ratio * 100).round()}%',
                            tone: reached ? K.badgeGreen : K.blue,
                          ),
                          if (g.ownerId == current.memberId)
                            IconButton(
                              tooltip: 'Edit ${g.title}',
                              visualDensity: VisualDensity.compact,
                              onPressed: busy ? null : () => _editGoal(g),
                              icon: const Icon(Icons.edit_outlined, size: 18),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        '${money(g.savedPaise)} of ${money(g.targetPaise)}',
                        style: K.small,
                      ),
                      const SizedBox(height: 10),
                      KProgress(ratio, fill: K.positive),
                      if (!reached) ...[
                        const SizedBox(height: 10),
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: busy ? null : () => _contribute(g),
                            icon: const Icon(Icons.add_rounded, size: 17),
                            label: const Text('Contribute'),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            ),
            const SizedBox(height: 8),
          ],
        const SizedBox(height: 16),
        if (_togetherListsReady) ...[
          SectionTitle(
            'Shared split lists',
            subtitle: togetherSplitLists.isEmpty
                ? 'Split bills and track settlements together'
                : '${togetherSplitLists.length} active',
          ),
          const SizedBox(height: 10),
          KCard(
            borderColor: K.border,
            onTap: () => pushPage(
              context,
              const ListsScreen(initialVisibility: ListVisibility.together),
            ),
            child: Row(
              children: [
                IconSquare(Icons.call_split_rounded, tone: K.lilac),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Shared split lists', style: K.bodyStrong),
                      const SizedBox(height: 2),
                      Text(
                        togetherSplitLists.isEmpty
                            ? 'Tap to create a shared split or shopping list'
                            : togetherSplitLists
                                  .take(2)
                                  .map((l) => l.name)
                                  .join(' · '),
                        style: K.small,
                      ),
                    ],
                  ),
                ),
                Icon(Icons.arrow_forward_rounded, size: 18, color: K.muted),
              ],
            ),
          ),
        ] else ...[
          SectionTitle(
            'Shared expenses',
            subtitle: current.expenses.isEmpty
                ? 'Shared bills appear here for both partners'
                : '${current.expenses.length} recorded',
          ),
          const SizedBox(height: 10),
          if (current.expenses.isEmpty)
            KCard(
              borderColor: K.border,
              child: Text(
                'No shared expenses yet. Tap Add shared expense to log one.',
                style: K.small,
              ),
            )
          else
            KCard(
              padding: EdgeInsets.zero,
              borderColor: K.border,
              child: Column(
                children: [
                  for (final (i, t) in current.expenses.indexed) ...[
                    if (i > 0) const Divider(height: 1, indent: 64),
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 13,
                      ),
                      child: Row(
                        children: [
                          IconSquare(
                            Icons.receipt_long_outlined,
                            tone: K.peach,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: AdaptivePair(
                              primary: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(t.title, style: K.bodyStrong),
                                  const SizedBox(height: 2),
                                  Text(
                                    _expenseSubtitle(
                                      t,
                                      current.memberId,
                                      partnerLabel,
                                    ),
                                    style: K.small,
                                  ),
                                ],
                              ),
                              secondary: MoneyLabel(
                                money(t.amountPaise, showPaise: true),
                                style: K.amount,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
        ],
        const SizedBox(height: 24),
        KCard(
          borderColor: K.border,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Close shared space', style: K.bodyStrong),
              const SizedBox(height: 4),
              Text(
                'Ends Together for both you and $partnerLabel. Your personal book remains intact.',
                style: K.small,
              ),
              const SizedBox(height: 8),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  style: TextButton.styleFrom(foregroundColor: K.destructive),
                  onPressed: busy ? null : () => _leaveSpace(partnerLabel),
                  child: const Text('Leave shared space'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  String _expenseSubtitle(
    SharedExpense expense,
    String memberId,
    String partnerLabel,
  ) {
    final paidByMe = expense.payerId == memberId;
    final ownerPct = (expense.ownerShareBps / 100).round();
    final myPct = expense.ownerId == memberId ? ownerPct : 100 - ownerPct;
    final payerText = paidByMe ? 'Paid by you' : 'Paid by $partnerLabel';
    return '$payerText · $myPct% yours · ${fullDate(expense.date)}';
  }

  @override
  Widget build(BuildContext context) {
    final current = overview;
    final space = current?.workspaceId;
    return Column(
      children: [
        SnappySize(
          child: busy
              ? const LinearProgressIndicator(minHeight: 3)
              : const SizedBox.shrink(),
        ),
        SnappySize(
          child: error != null
              ? Padding(
                  padding: const EdgeInsets.fromLTRB(20, 8, 20, 4),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      color: K.badgeRed.bg,
                      borderRadius: BorderRadius.circular(K.rSm),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: Notice(
                            error!,
                            tone: K.badgeRed,
                            icon: Icons.error_outline_rounded,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Dismiss',
                          visualDensity: VisualDensity.compact,
                          onPressed: () => setState(() => error = null),
                          icon: Icon(
                            Icons.close_rounded,
                            size: 18,
                            color: K.badgeRed.fg,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : const SizedBox.shrink(),
        ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: () => run(() async {}),
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 92),
              children: [
                SnappySwitcher(
                  child: current == null
                      ? KCard(
                          key: const ValueKey('together-loading'),
                          borderColor: K.border,
                          padding: const EdgeInsets.all(20),
                          child: Row(
                            children: [
                              IconSquare(Icons.sync_rounded, tone: K.blue),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Text(
                                  'Loading your shared space…',
                                  style: K.body,
                                ),
                              ),
                            ],
                          ),
                        )
                      : space == null
                      ? KeyedSubtree(
                          key: ValueKey(
                            'together-solo-${current.inviteCode != null}',
                          ),
                          child: _buildSolo(current),
                        )
                      : KeyedSubtree(
                          key: ValueKey('together-linked-$space'),
                          child: _buildLinked(current, space),
                        ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
