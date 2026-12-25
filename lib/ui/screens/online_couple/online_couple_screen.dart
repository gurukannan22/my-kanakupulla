import 'dart:math' as math;
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../explore/feature_tile.dart';
import '../explore/app_features.dart';
import '../../common/category_circle.dart';
import '../../common/press_scale.dart';
import '../../common/row_actions.dart';
import '../../common/soft_button.dart';
import '../../common/person_circle.dart';
import '../../../application/together_repository.dart';
import '../../../domain/couple_link.dart';
import '../../../domain/categories.dart';
import '../../../domain/ledger.dart' show TransactionKind, summarize;
import '../../../domain/list_split_engine.dart' show ListMember;
import '../../../domain/lists.dart';
import '../../../domain/shared_finances.dart';
import '../../common/adaptive_pair.dart';
import '../../common/amount_dialog.dart';
import '../../common/book_scope.dart';
import '../../common/control_animation.dart';
import '../../common/eye_button.dart';
import '../../common/full_date.dart';
import '../../common/confirm_removal.dart';
import '../../common/k_card.dart';
import '../../common/k_progress.dart';
import '../../common/ledger_icons.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../common/money_label.dart';
import '../../common/notice.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../theme.dart';
import '../../common/header_block.dart';
import '../../shell/tab_page.dart';
import '../lists/lists_screen.dart';
import 'shared_amount_form.dart';
import '../../common/animated_money.dart';
import '../../common/page_tint.dart';
import '../../common/dialog_actions.dart';

/// The first day of [date]'s month, as shared totals name it.
String isoMonth(DateTime date) =>
    DateTime(date.year, date.month).toIso8601String().substring(0, 10);

class OnlineCoupleScreen extends ConsumerStatefulWidget implements TintedPage {
  const OnlineCoupleScreen({super.key, required this.repository});

  final TogetherRepository repository;
  @override
  Color pageTint(BuildContext context) => PageTint.together;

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
  final _expensesKey = GlobalKey();
  final _budgetsKey = GlobalKey();
  final _goalsKey = GlobalKey();
  final _totalsKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    overview = repository.cached;
    busy = overview == null;
    if (busy || repository is TogetherListsGateway) {
      unawaited(run(() async {}));
    }
  }

  void _showOverview(TogetherOverview next) {
    if (overview?.workspaceId != next.workspaceId) {
      _togetherListsReady = false;
      _migrationNotice = null;
      if (repository is TogetherListsGateway) {
        final app = ref.read(bookControllerProvider);
        app.onSyncTogetherLists = null;
        app.openTogetherSpace(next.workspaceId);
      }
    }
    overview = next;
  }

  Future<void> _syncTogetherLists(TogetherOverview? next) async {
    final repo = repository;
    if (repo is! TogetherListsGateway || !mounted) return;
    final gateway = repo as TogetherListsGateway;
    final app = ref.read(bookControllerProvider);
    final space = next?.workspaceId;
    if (space == null) {
      app.openTogetherSpace(null);
      app.onSyncTogetherLists = null;
      _togetherListsReady = false;
      _migrationNotice = null;
      return;
    }
    app.openTogetherSpace(space);
    app.onSyncTogetherLists = (lists, shared) =>
        gateway.pushTogetherLists(space, lists, shared: shared);
    // Changes made on this phone go first, or the fetched lists would undo
    // them. A list changed while fetching is sent and fetched again.
    for (var tries = 0; ; tries++) {
      try {
        await app.sendTogetherLists();
      } on TogetherFailure catch (failure) {
        if (!failure.refused) rethrow;
        // The shared space refused a change, such as one to a list the
        // partner deleted. What is there now is right.
      }
      final edits = app.togetherListEdits;
      final remoteLists = await gateway.fetchTogetherLists(space);
      if (!mounted) return;
      if (edits != app.togetherListEdits && tries < 3) continue;
      app.openTogetherSpace(space, overview: next);
      app.replaceTogetherLists(remoteLists);
      break;
    }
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
        await app.sendTogetherLists();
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

  /// Runs [action], then loads the shared space again. False when the action
  /// itself failed, so nothing typed for it has to be lost.
  Future<bool> run(Future<void> Function() action) async {
    var done = false;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await action();
      done = true;
      final refreshed = await repository.refresh();
      if (mounted) {
        _showOverview(refreshed);
        await _syncTogetherLists(refreshed);
      }
    } on TogetherFailure catch (failure) {
      error = failure.message;
      try {
        final refreshed = await repository.refresh();
        if (mounted) _showOverview(refreshed);
      } catch (_) {}
    } catch (_) {
      error = done
          ? 'Could not load the shared space. Check your internet connection and tap Refresh.'
          : 'This may not have been saved. Check your internet connection, tap Refresh and look before you try again.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
    return done;
  }

  /// Asks for a shared entry and saves it. When that fails the form opens
  /// again with what was typed and the reason.
  Future<void> _ask(
    SharedEntry kind,
    Future<void> Function(SharedAmount entry) save, {
    SharedEdit? edit,
  }) async {
    SharedAmount? draft;
    String? problem;
    while (mounted) {
      final entry = await showSharedAmountForm(
        context,
        kind,
        edit: edit,
        draft: draft,
        problem: problem,
      );
      if (entry == null || !mounted) return;
      if (await run(() => save(entry)) || !mounted) return;
      draft = entry;
      problem = error;
      setState(() => error = null);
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
              DialogActions(
                children: [
                  TextButton(
                    onPressed: () => Navigator.pop(ctx),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(onPressed: submit, child: const Text('Join')),
                ],
              ),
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
    await _ask(
      SharedEntry.expense,
      (entry) => repository.recordExpense(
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
    final month = isoMonth(now);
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
          DialogActions(
            children: [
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

  Future<void> _addBudget(String space) => _ask(
    SharedEntry.budget,
    (entry) => repository.addBudget(space, entry.name, entry.paise),
  );

  Future<void> _addGoal(String space) => _ask(
    SharedEntry.goal,
    (entry) => repository.addGoal(space, entry.name, entry.paise),
  );

  Future<void> _editBudget(SharedBudget budget) => _ask(
    SharedEntry.budget,
    (entry) => repository.updateBudget(budget.id, entry.name, entry.paise),
    edit: (
      name: budget.title,
      paise: budget.limitPaise,
      minPaise: 1,
      onDelete: () => unawaited(_deleteBudget(budget)),
    ),
  );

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

  Future<void> _editGoal(SharedGoal goal) => _ask(
    SharedEntry.goal,
    (entry) => repository.updateGoal(goal.id, entry.name, entry.paise),
    edit: (
      name: goal.title,
      paise: goal.targetPaise,
      minPaise: goal.savedPaise < 1 ? 1 : goal.savedPaise,
      onDelete: () => unawaited(_deleteGoal(goal)),
    ),
  );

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
          DialogActions(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: K.destructiveFill,
                ),
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Leave'),
              ),
            ],
          ),
        ],
      ),
    );
    if (ok == true && mounted) {
      await run(() async {
        await repository.leave();
        if (overview case final current? when mounted) {
          _showOverview(TogetherOverview(memberId: current.memberId));
        }
      });
    }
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
    final shared = MenuGroup(
      title: 'What gets shared',
      children: const [
        MenuRow(
          icon: Icons.receipt_long_rounded,
          title: 'Shared expenses & settlements',
          subtitle: 'Split bills and track who owes whom.',
        ),
        MenuRow(
          icon: Icons.bar_chart_rounded,
          title: 'Monthly totals (optional)',
          subtitle: 'Share aggregate income and spending totals only.',
        ),
        MenuRow(
          icon: Icons.savings_rounded,
          title: 'Joint budgets & goals',
          subtitle: 'Plan household limits and shared savings targets.',
        ),
      ],
    );
    if (code == null) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TogetherHero(
            title: 'Link with a partner',
            message: 'Pair once to split expenses, track joint budgets, and save toward shared goals.',
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(K.pad, K.s4, K.pad, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                FilledButton.icon(
                  onPressed: busy ? null : () => run(repository.createInvite),
                  icon: const Icon(Icons.person_add_alt_1_rounded, size: 20),
                  label: const Text('Generate invitation'),
                ),
                const SizedBox(height: K.s2),
                SoftButton(
                  onPressed: busy ? null : _joinPartner,
                  icon: Icons.vpn_key_rounded,
                  label: 'Join partner',
                ),
                const SizedBox(height: K.s4),
                shared,
              ],
            ),
          ),
        ],
      );
    }
    Widget pair(Widget a, Widget b) => Row(
      children: [
        Expanded(child: a),
        const SizedBox(width: K.s2),
        Expanded(child: b),
      ],
    );
    return Padding(
      padding: const EdgeInsets.fromLTRB(K.pad, K.s3, K.pad, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const SectionTitle('Invitation code', note: 'Active'),
          Container(
            decoration: BoxDecoration(
              color: context.tint,
              borderRadius: BorderRadius.circular(K.rMd),
            ),
            padding: const EdgeInsets.symmetric(
              horizontal: K.s4,
              vertical: K.s5,
            ),
            child: Column(
              children: [
                FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SelectableText(
                    formatPairingCode(code),
                    style: K.heroAmount.copyWith(letterSpacing: 4),
                  ),
                ),
                const SizedBox(height: K.s1),
                Text(
                  'One-time use · ${_expiryLabel(current?.inviteExpiresAt)}',
                  textAlign: TextAlign.center,
                  style: K.headerNote,
                ),
              ],
            ),
          ),
          const SizedBox(height: K.s3),
          pair(
            FilledButton.icon(
              onPressed: busy
                  ? null
                  : () => _copyInvite(formatPairingCode(code)),
              icon: const Icon(Icons.copy_rounded, size: 18),
              label: const FittedBox(
                fit: BoxFit.scaleDown,
                child: Text('Copy code'),
              ),
            ),
            SoftButton(
              onPressed: busy ? null : () => run(repository.createInvite),
              icon: Icons.refresh_rounded,
              label: 'New code',
            ),
          ),
          const SizedBox(height: K.s2),
          pair(
            SoftButton(
              onPressed: busy ? null : () => run(() async {}),
              label: 'Check status',
            ),
            SoftButton(
              onPressed: busy
                  ? null
                  : () => run(() => repository.cancelInvite(code)),
              label: 'Cancel invitation',
            ),
          ),
          const SizedBox(height: K.s3),
          shared,
          const SizedBox(height: K.s3),
          KCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Have a code from your partner instead?', style: K.title),
                const SizedBox(height: 2),
                Text(
                  'Joining replaces your pending invite and opens your shared space.',
                  style: K.small,
                ),
                const SizedBox(height: K.s3),
                SoftButton(
                  onPressed: busy ? null : _joinPartner,
                  label: 'Join partner',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  void _showSection(GlobalKey key) {
    final at = key.currentContext;
    if (at == null) return;
    unawaited(
      Scrollable.ensureVisible(
        at,
        duration: MediaQuery.disableAnimationsOf(context)
            ? Duration.zero
            : const Duration(milliseconds: 350),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  /// Follows the owner's choice to hide amounts, like every other page.
  bool get _shown => ref.read(bookControllerProvider).showBalance;
  String _money(int paise, {bool showPaise = false}) =>
      _shown ? money(paise, showPaise: showPaise) : K.masked;

  Widget _buildLinked(TogetherOverview current, String space) {
    final app = ref.watch(bookStateProvider).controller;
    final splitLists = app
        .listsFor('together')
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
    final listSpending = _togetherListsReady
        ? app.togetherBudgetSpendingIn(
            now,
            today: now,
            memberId: current.memberId,
            partnerId: current.partnerId,
          )
        : null;
    final spent =
        listSpending?.spentPaise ??
        (_migrationNotice != null ? current.spendingIn(now) : null);
    final spendingComplete = listSpending?.incomplete == false;
    // Every shared budget counts all shared spending, so the lowest limit is
    // the one that is reached first.
    final lowest =
        current.budgets.fold<int?>(
          null,
          (low, b) => low == null || b.limitPaise < low ? b.limitPaise : low,
        ) ??
        0;
    final left = spendingComplete && spent != null ? lowest - spent : null;
    void openLists() => pushPage(
      context,
      const ListsScreen(initialVisibility: ListVisibility.together),
    );
    final thisMonth = isoMonth(now);
    final sharesNow = current.summaries.any(
      (s) => s.ownerId == current.memberId && s.month == thisMonth,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _balance(current, net, partnerLabel, app.ownName),
        Padding(
          padding: const EdgeInsets.fromLTRB(K.pad, K.s4, K.pad, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (_migrationNotice != null) ...[
                Notice(_migrationNotice!, tone: K.noticeWarn),
                const SizedBox(height: K.s3),
              ],
              TileGrid([
                if (_togetherListsReady)
                  ColorTile(
                    color: PageTint.together,
                    icon: Icons.call_split_rounded,
                    title: 'Shared split lists',
                    status: splitLists.isEmpty
                        ? 'Split bills together'
                        : '${splitLists.length} active',
                    onTap: openLists,
                  )
                else
                  ColorTile(
                    color: const Color(0xff5a3d8a),
                    icon: Icons.receipt_long_rounded,
                    title: 'Shared expenses',
                    status: current.expenses.isEmpty
                        ? 'None yet'
                        : '${current.expenses.length} recorded',
                    onTap: () => _showSection(_expensesKey),
                  ),
                ColorTile(
                  color: AppFeature.budgets.color,
                  icon: Icons.pie_chart_rounded,
                  title: 'Shared budgets',
                  status: current.budgets.isEmpty
                      ? 'None yet'
                      : spent == null
                      ? 'Waiting for lists'
                      : left == null
                      ? 'Total incomplete'
                      : left < 0
                      ? 'Over ${_money(-left)}'
                      : '${_money(left)} left',
                  onTap: () => _showSection(_budgetsKey),
                ),
                ColorTile(
                  color: AppFeature.goals.color,
                  icon: Icons.savings_rounded,
                  title: 'Shared goals',
                  status: switch (current.goals) {
                    [] => 'None yet',
                    [final g] => '${g.title} ${_percent(g)}%',
                    final all => '${all.length} goals',
                  },
                  onTap: () => _showSection(_goalsKey),
                ),
                ColorTile(
                  color: AppFeature.statistics.color,
                  icon: Icons.bar_chart_rounded,
                  title: 'Monthly totals',
                  status: sharesNow ? 'You share yours' : 'Yours are private',
                  onTap: () => _showSection(_totalsKey),
                ),
              ]),
              const SizedBox(height: K.s3),
              if (!_togetherListsReady) ...[
                SectionTitle(
                  'Shared expenses',
                  key: _expensesKey,
                  action: 'Add expense',
                  onAction: busy ? null : _addExpense,
                ),
                if (current.expenses.isEmpty)
                  const _Quiet('Shared bills appear here for both partners.')
                else
                  for (final t in current.expenses)
                    _expenseRow(t, current.memberId, partnerLabel),
                const SizedBox(height: K.s3),
              ],
              SectionTitle(
                'Shared budgets',
                key: _budgetsKey,
                action: 'Add budget',
                onAction: busy ? null : () => _addBudget(space),
              ),
              if (current.budgets.isEmpty)
                const _Quiet('Add one to watch joint spending this month.')
              else ...[
                for (final b in current.budgets)
                  _budgetRow(b, spent, complete: spendingComplete),
                if (listSpending?.unlinkedListName case final listName?)
                  _Quiet('Link the missing partner in $listName.'),
                if (current.budgets.length > 1)
                  const _Quiet(
                    'Each budget counts all shared spending this month.',
                  ),
              ],
              const SizedBox(height: K.s3),
              SectionTitle(
                'Shared goals',
                key: _goalsKey,
                action: 'Add goal',
                onAction: busy ? null : () => _addGoal(space),
              ),
              if (current.goals.isEmpty)
                const _Quiet('Add one to save together.')
              else
                for (final g in current.goals) _goalRow(g, current.memberId),
              const SizedBox(height: K.s3),
              SectionTitle('Monthly totals', key: _totalsKey),
              if (current.summaries.isEmpty)
                _Quiet(
                  'Share your ${monthYear(now)} totals when you are ready to compare.',
                ),
              for (final month in {for (final s in current.summaries) s.month})
                _monthTotals(current, space, month, partnerLabel),
              if (!sharesNow)
                SoftButton(
                  onPressed: busy ? null : () => _shareTotals(current),
                  icon: Icons.bar_chart_rounded,
                  label: 'Share my monthly totals',
                ),
              const SizedBox(height: K.s4),
              SectionTitle(
                'Close shared space',
                subtitle:
                    'Ends Together for both you and $partnerLabel. Your personal book remains intact.',
              ),
              const SizedBox(height: K.s3),
              OutlinedButton.icon(
                onPressed: busy ? null : () => _leaveSpace(partnerLabel),
                icon: const Icon(Icons.logout_rounded, size: 20),
                label: const Text('Leave shared space'),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _balance(
    TogetherOverview current,
    int net,
    String partner,
    String? ownName,
  ) {
    final settle = !_togetherListsReady && net != 0
        ? FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: K.onTint,
              foregroundColor: context.tint,
              minimumSize: const Size(48, 46),
              padding: const EdgeInsets.symmetric(horizontal: K.s3),
              textStyle: K.small.copyWith(fontWeight: FontWeight.w600),
            ),
            onPressed: busy ? null : () => _settleBalance(net),
            child: const Text('Record settlement'),
          )
        : null;
    final who = Row(
      children: [
        SizedBox(
          width: 68,
          height: 40,
          child: Stack(
            children: [
              PersonCircle(ownName ?? 'You', index: 0, size: 40),
              Positioned(
                left: 28,
                child: PersonCircle(partner, index: 2, size: 40),
              ),
            ],
          ),
        ),
        const SizedBox(width: K.s2),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('With $partner', style: K.title.copyWith(color: K.onTint)),
              Text(
                current.linkedAt == null
                    ? 'Shared household space'
                    : 'Linked since ${fullDate(current.linkedAt!)}',
                style: K.headerNote,
              ),
            ],
          ),
        ),
      ],
    );
    return HeaderBlock(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (settle == null)
            who
          else
            AdaptivePair(primary: who, secondary: settle),
          const SizedBox(height: K.s3),
          Row(
            children: [
              Expanded(
                child: HeaderFigure(
                  label: net == 0
                      ? 'All settled'
                      : net > 0
                      ? '$partner owes you'
                      : 'You owe $partner',
                  figure: _shown
                      ? AnimatedMoney(net.abs(), style: K.heroAmount)
                      : Text(K.masked, style: K.heroAmount),
                ),
              ),
              const EyeButton(),
            ],
          ),
        ],
      ),
    );
  }

  Widget _expenseRow(SharedExpense t, String memberId, String partner) =>
      MenuRow(
        icon: Icons.receipt_long_rounded,
        leading: CategoryCircle(
          categoryForTitle(t.title, TransactionKind.expense, const []) ?? '',
        ),
        title: t.title,
        subtitle: _expenseSubtitle(t, memberId, partner),
        value: MoneyLabel(
          _money(t.amountPaise, showPaise: true),
          style: K.amount,
        ),
      );

  Widget _budgetRow(SharedBudget b, int? spent, {required bool complete}) {
    final left = complete && spent != null ? b.limitPaise - spent : null;
    final over = left != null && left < 0;
    return _MeterRow(
      title: b.title,
      figure: left == null
          ? '—'
          : over
          ? 'Over ${_money(-left)}'
          : '${_money(left)} left',
      note: spent == null
          ? '${_money(b.limitPaise)} limit'
          : '${_money(spent)} of ${_money(b.limitPaise)}',
      value: left == null || spent == null
          ? null
          : b.limitPaise <= 0
          ? 1
          : spent / b.limitPaise,
      warn: over,
      hint: 'Edit budget',
      onTap: busy ? null : () => _editBudget(b),
    );
  }

  static int _percent(SharedGoal g) => g.targetPaise <= 0
      ? 100
      : (g.savedPaise * 100 / g.targetPaise).clamp(0, 100).round();

  Widget _goalRow(SharedGoal g, String memberId) {
    final reached = g.savedPaise >= g.targetPaise;
    return _MeterRow(
      title: g.title,
      figure: reached ? 'Reached' : '${_percent(g)}%',
      note: '${_money(g.savedPaise)} of ${_money(g.targetPaise)}',
      value: _percent(g) / 100,
      actions: [
        if (!reached)
          TextButton(
            onPressed: busy ? null : () => _contribute(g),
            child: const Text('Contribute'),
          ),
        if (g.ownerId == memberId)
          TextButton(
            onPressed: busy ? null : () => _editGoal(g),
            child: Text('Edit', semanticsLabel: 'Edit ${g.title}'),
          ),
      ],
      strong: !reached,
    );
  }

  Widget _monthTotals(
    TogetherOverview current,
    String space,
    String month,
    String partner,
  ) {
    final totals = current.summaries.where((s) => s.month == month).toList();
    final mine = totals.any((s) => s.ownerId == current.memberId);
    final most = totals.fold(
      1,
      (most, s) => math.max(most, math.max(s.incomePaise, s.expensePaise)),
    );
    return Padding(
      padding: const EdgeInsets.only(bottom: K.s4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
            child: Text(_formatMonth(month), style: K.small),
          ),
          const SizedBox(height: K.s2),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              for (final s in totals)
                Expanded(
                  child: _PersonTotals(
                    name: s.ownerId == current.memberId ? 'You' : partner,
                    income: s.incomePaise,
                    spending: s.expensePaise,
                    most: most,
                    hidden: !_shown,
                  ),
                ),
            ],
          ),
          if (mine) ...[
            const SizedBox(height: K.s3),
            Row(
              children: [
                if (month == isoMonth(DateTime.now())) ...[
                  Expanded(
                    child: SoftButton(
                      onPressed: busy ? null : () => _shareTotals(current),
                      icon: Icons.refresh_rounded,
                      label: 'Update totals',
                    ),
                  ),
                  const SizedBox(width: K.s2),
                ],
                Expanded(
                  child: SoftButton(
                    onPressed: busy
                        ? null
                        : () =>
                              run(() => repository.removeTotals(space, month)),
                    label: 'Stop sharing totals',
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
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
    return TabPage(
      title: 'Together',
      action: IconButton(
        tooltip: 'Refresh shared space',
        color: K.onTint,
        disabledColor: K.onTint.withValues(alpha: .4),
        onPressed: busy ? null : () => run(() async {}),
        icon: const Icon(Icons.refresh_rounded),
      ),
      body: Column(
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
                padding: const EdgeInsets.only(bottom: K.s8),
                children: [
                  SnappySwitcher(
                    child: current == null
                        ? Padding(
                            key: const ValueKey('together-loading'),
                            padding: const EdgeInsets.all(20),
                            child: Row(
                              children: [
                                Icon(
                                  Icons.sync_rounded,
                                  color: context.tintInk,
                                ),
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
      ),
    );
  }
}

/// The coloured top before two people are linked.
class TogetherHero extends StatelessWidget {
  const TogetherHero({
    super.key,
    required this.title,
    required this.message,
    this.icon = Icons.person_rounded,
    this.second = Icons.person_add_alt_1_rounded,
  });
  final String title, message;
  final IconData icon;
  final IconData? second;

  @override
  Widget build(BuildContext context) => HeaderBlock(
    padding: const EdgeInsets.fromLTRB(K.s8, K.s2, K.s8, K.s6),
    child: Column(
      children: [
        SizedBox(
          width: second == null ? 76 : 134,
          height: 76,
          child: Stack(
            children: [
              if (second case final second?)
                Positioned(
                  right: 0,
                  child: CircleAvatar(
                    radius: 38,
                    backgroundColor: K.onTintFill,
                    child: Padding(
                      padding: const EdgeInsets.only(left: K.s2),
                      child: Icon(second, size: 34, color: K.onTint),
                    ),
                  ),
                ),
              CircleAvatar(
                radius: 38,
                backgroundColor: K.onTint,
                child: Icon(icon, size: 38, color: context.tint),
              ),
            ],
          ),
        ),
        const SizedBox(height: K.s3),
        Text(
          title,
          textAlign: TextAlign.center,
          style: K.h2.copyWith(color: K.onTint),
        ),
        const SizedBox(height: K.s2),
        Text(message, textAlign: TextAlign.center, style: K.headerNote),
      ],
    ),
  );
}

class _Quiet extends StatelessWidget {
  const _Quiet(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(K.rowPad, 0, K.rowPad, K.s3),
    child: Text(text, style: K.small),
  );
}

/// A shared budget or goal: its name, how far along it is and a meter.
class _MeterRow extends StatelessWidget {
  const _MeterRow({
    required this.title,
    required this.figure,
    required this.note,
    required this.value,
    this.warn = false,
    this.strong = false,
    this.actions = const [],
    this.hint,
    this.onTap,
  });
  final String title, figure, note;
  final double? value;
  final bool warn, strong;
  final List<Widget> actions;
  final String? hint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final progress = value;
    final row = Padding(
      padding: const EdgeInsets.fromLTRB(K.rowPad, K.s2, K.rowPad, K.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          AdaptivePair(
            primary: Text(title, style: K.title),
            secondary: Text(
              figure,
              style: K.title.copyWith(color: warn ? K.destructive : K.text),
            ),
          ),
          if (progress != null) ...[
            const SizedBox(height: K.s2),
            KProgress(
              progress,
              fill: warn ? K.destructive : context.tintInk,
              label: title,
            ),
          ],
          const SizedBox(height: K.s1),
          if (actions.isEmpty)
            Text(note, style: K.small)
          else
            AdaptivePair(
              primary: Text(note, style: K.small),
              secondary: RowActions(strong: strong, children: actions),
            ),
        ],
      ),
    );
    if (onTap == null) return row;
    return Semantics(
      button: true,
      hint: hint,
      child: PressInk(
        borderRadius: BorderRadius.circular(K.rSm),
        onTap: onTap,
        child: row,
      ),
    );
  }
}

/// One partner's month: income beside spending, as bars and as figures.
class _PersonTotals extends StatelessWidget {
  const _PersonTotals({
    required this.name,
    required this.income,
    required this.spending,
    required this.most,
    required this.hidden,
  });
  final bool hidden;
  final String name;
  final int income, spending, most;

  @override
  Widget build(BuildContext context) {
    Widget bar(int paise, Color color) => Container(
      width: 16,
      height: hidden ? 6 : 6 + 90 * paise.clamp(0, most) / most,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(K.rXs),
      ),
    );
    Widget figure(IconData arrow, int paise, String label, Color color) =>
        Semantics(
          label: '$label ${hidden ? 'hidden' : money(paise)}',
          excludeSemantics: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                Icon(arrow, size: 16, color: color),
                const SizedBox(width: 2),
                Text(hidden ? K.masked : money(paise), style: K.bodyStrong),
              ],
            ),
          ),
        );
    return Column(
      children: [
        ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              bar(income, K.income),
              const SizedBox(width: K.s1),
              bar(spending, K.expense),
            ],
          ),
        ),
        const SizedBox(height: K.s2),
        Text(name, style: K.title, textAlign: TextAlign.center),
        figure(kindIcon(TransactionKind.income), income, 'Income', K.income),
        figure(
          kindIcon(TransactionKind.expense),
          spending,
          'Spending',
          K.expense,
        ),
      ],
    );
  }
}
