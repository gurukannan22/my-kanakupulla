import 'package:flutter/semantics.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/person_circle.dart';
import '../../../application/app_controller.dart';
import '../../../domain/flat_and_food.dart';
import '../../../domain/ledger.dart';
import '../../../domain/list_pdf_model.dart';
import '../../../domain/list_split_engine.dart';
import '../../../domain/lists.dart';
import '../../../domain/money.dart';
import '../../common/category_picker.dart';
import '../../common/account_identity.dart';
import '../../common/amount_field.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/calendar_date_field.dart';
import '../../common/confirm_removal.dart';
import '../../common/contact_picker.dart';
import '../../common/name_suggestions.dart';
import '../../common/control_animation.dart';
import '../../common/keyboard_motion.dart';
import '../../common/empty_state.dart';
import '../../common/k_badge.dart';
import '../../common/money_label.dart';
import '../../common/notice.dart';
import '../../common/picker_bottom_bar.dart';
import '../../common/pill_choices.dart';
import '../../common/sheet_select_field.dart';
import '../../theme.dart';
import '../../common/full_date.dart';
import '../../common/press_scale.dart';
import '../../common/thumb_bar.dart';
import '../../common/add_action.dart';
import '../../common/page_tint.dart';
import '../../common/push_page.dart';
import '../../common/adaptive_pair.dart';
import '../../common/category_circle.dart';
import '../../common/form_page.dart';
import '../../common/header_block.dart';
import '../../common/menu_row.dart';
import '../../common/row_actions.dart';
import '../../common/section_title.dart';
import '../../common/segmented.dart';
import '../../common/soft_button.dart';
import '../../common/sub_page.dart';
import '../../common/dialog_actions.dart';

class SplitListScreen extends ConsumerStatefulWidget implements TintedPage {
  const SplitListScreen({super.key, required this.listId});

  final String listId;

  @override
  Color pageTint(BuildContext context) => splitListTint;

  @override
  ConsumerState<SplitListScreen> createState() => _SplitListScreenState();
}

class _SplitListScreenState extends ConsumerState<SplitListScreen> {
  int _tab = 0;

  Future<void> _toggleLock(AppController app, AppList list) async {
    final next = !list.isLocked;
    final ok = app.setSplitListLocked(list.id, next);
    if (!mounted) return;
    if (!ok) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Assign a payer to every entry before locking.'),
        ),
      );
    }
  }

  Future<void> _openShareSheet(AppController app, AppList list) async {
    final report = app.splitReportForPdf(list.id);
    if (report == null) return;
    final fileName = buildSplitPdfFileName(list.name);
    final summaryText = buildSplitSummaryText(report);
    final messenger = ScaffoldMessenger.of(context);
    final services = ref.read(deviceServicesProvider);

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (sheetContext) => _SplitShareSheet(
        fileName: fileName,
        summaryText: summaryText,
        onSharePdf: () async {
          Navigator.pop(sheetContext);
          final ok =
              await services?.shareSplitListPdf(
                fileName: fileName,
                report: report,
              ) ??
              false;
          if (!mounted) return;
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                ok ? 'Ready to share $fileName' : 'Unable to share PDF.',
              ),
            ),
          );
        },
        onDownloadPdf: () async {
          Navigator.pop(sheetContext);
          final ok =
              await services?.exportSplitListPdf(
                fileName: fileName,
                report: report,
              ) ??
              false;
          if (!mounted) return;
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                ok ? 'Saved $fileName' : 'Download cancelled or unavailable.',
              ),
            ),
          );
        },
        onShareText: () async {
          Navigator.pop(sheetContext);
          final ok =
              await services?.shareText(
                subject: report.title,
                text: summaryText,
              ) ??
              false;
          if (!ok) {
            await Clipboard.setData(ClipboardData(text: summaryText));
          }
          if (!mounted) return;
          messenger.showSnackBar(
            SnackBar(
              content: Text(
                ok ? 'Summary ready to share.' : 'Summary copied to clipboard.',
              ),
            ),
          );
        },
        onCopyText: () async {
          await Clipboard.setData(ClipboardData(text: summaryText));
          if (sheetContext.mounted) Navigator.pop(sheetContext);
          if (!mounted) return;
          messenger.showSnackBar(
            const SnackBar(content: Text('Settle summary copied.')),
          );
        },
      ),
    );
  }

  Future<void> _editList(AppController app, AppList list) async {
    final updated = await showSnappyDialog<({String name, String currency})>(
      context: context,
      builder: (_) => _EditSplitListDialog(list: list),
    );
    if (updated != null) {
      app.saveAppList(
        list.copyWith(
          name: updated.name,
          currency: updated.currency,
          updatedAt: DateTime.now(),
        ),
      );
    }
  }

  Future<void> _openEntrySheet(
    AppController app,
    AppList list, {
    ListEntry? existing,
  }) async {
    if (list.isLocked) return;
    final members = app.membersForList(list.id);
    if (members.where((m) => !m.archived).isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Add at least one member first.')),
      );
      return;
    }
    await pushPage<bool>(
      context,
      _SplitEntryFormPage(app: app, list: list, existing: existing),
    );
  }

  Future<void> _openPaymentSheet(
    AppController app,
    AppList list, {
    String? initialFromMemberId,
    String? initialToMemberId,
    int? initialAmountPaise,
    ListPayment? existing,
  }) async {
    if (list.isLocked) return;
    final members = app
        .membersForList(list.id)
        .where((m) => !m.archived)
        .toList();
    if (existing == null && members.length < 2) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add another member to record a payment.'),
        ),
      );
      return;
    }
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (_) => _RecordSplitPaymentSheet(
        app: app,
        list: list,
        initialFromMemberId: initialFromMemberId,
        initialToMemberId: initialToMemberId,
        initialAmountPaise: initialAmountPaise,
        existing: existing,
      ),
    );
  }

  Future<void> _openMemberSheet(
    AppController app,
    AppList list, {
    ListMember? existing,
    bool initialIsKitty = false,
  }) async {
    if (list.isLocked) return;
    await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (_) => _SplitMemberFormSheet(
        app: app,
        listId: list.id,
        existing: existing,
        initialIsKitty: initialIsKitty,
      ),
    );
  }

  Future<void> _addMembersFromContacts(
    AppController app,
    AppList list,
    List<ListMember> members,
  ) async {
    if (list.isLocked) return;
    final existing = [
      for (final member in members)
        if (!member.archived) member.name,
    ];
    final picked = await pickContactNames(
      context,
      ref.read(deviceServicesProvider),
      title: 'Add members',
      existingNames: existing,
    );
    if (picked == null || picked.isEmpty || !mounted) return;
    final seen = {for (final name in existing) name.toLowerCase()};
    for (final name in picked) {
      final trimmed = name.trim();
      if (app.existingSplitPartnerName(list.id, trimmed) case final partner?) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('$partner is already a member.')),
        );
        continue;
      }
      if (trimmed.isEmpty || !seen.add(trimmed.toLowerCase())) continue;
      app.addSplitMember(listId: list.id, name: trimmed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final list = app.listById(widget.listId);
    if (list == null || !list.isSplit) {
      return Scaffold(
        appBar: AppBar(title: const Text('Split list')),
        body: const EmptyState(
          title: 'List not found',
          message: 'This split list may have been removed.',
        ),
      );
    }

    final members = app.membersForList(list.id);
    final entries = app.entriesForList(list.id);
    final payments = app.paymentsForList(list.id);
    final summary = app.splitSummary(list.id)!;
    final memberMap = {for (final m in members) m.id: m};
    final meMember = members.where((m) => m.isMe).firstOrNull;

    String fmt(int paise, {bool signed = false}) =>
        app.showBalance ? _money(paise, signed: signed) : K.masked;

    final net = summary.myNetPaise;
    final active = members.where((m) => !m.archived).length;
    final states = [
      if (list.isTogether) 'Together',
      if (list.currency != 'INR') list.currency,
      if (list.isLocked) 'Locked',
      if (list.isSettled) 'Settled',
    ];
    return SubPage(
      title: list.name,
      actions: [
        IconButton(
          tooltip: 'Share or download',
          onPressed: () => _openShareSheet(app, list),
          icon: const Icon(Icons.ios_share_rounded),
        ),
        PopupMenuButton<String>(
          tooltip: 'More options',
          onSelected: (action) async {
            switch (action) {
              case 'rename':
                await _editList(app, list);
              case 'settled':
                final ok = app.markSplitListSettled(list.id, !list.isSettled);
                if (!ok && context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Assign a payer to every entry before settling.',
                      ),
                    ),
                  );
                }
              case 'archive':
                app.archiveAppList(list.id, archived: !list.isArchived);
              case 'delete':
                final navigator = Navigator.of(context);
                final confirmed = await confirmRemoval(
                  context,
                  title: 'Delete “${list.name}”?',
                  message: 'This removes the list and its entries and payments. Linked records stay in your book.',
                );
                if (!confirmed || !mounted) return;
                app.deleteAppList(list.id);
                navigator.pop();
            }
          },
          itemBuilder: (_) => [
            const PopupMenuItem(value: 'rename', child: Text('Edit list')),
            PopupMenuItem(
              value: 'settled',
              child: Text(list.isSettled ? 'Mark active' : 'Mark settled'),
            ),
            PopupMenuItem(
              value: 'archive',
              child: Text(list.isArchived ? 'Restore' : 'Archive'),
            ),
            const PopupMenuItem(value: 'delete', child: Text('Delete')),
          ],
        ),
      ],
      hero: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (states.isNotEmpty) ...[
            Text(states.join(' · '), style: K.headerNote),
            const SizedBox(height: K.s2),
          ],
          HeaderPair([
            ('Total spent', fmt(summary.totalSpentPaise)),
            ('Your share', fmt(summary.mySharePaise)),
            (
              'Your net',
              net > 0
                  ? 'Owed ${fmt(net)}'
                  : net < 0
                  ? 'You owe ${fmt(-net)}'
                  : summary.hasUnassignedPayers
                  ? 'Payer needed'
                  : entries.isEmpty
                  ? 'No entries'
                  : 'Settled',
            ),
          ]),
          const SizedBox(height: K.s4),
          Segmented<int>(
            options: {
              0: 'Entries (${entries.length})',
              1: 'Settle up',
              2: 'Members ($active)',
            },
            value: _tab,
            onChanged: (v) => setState(() => _tab = v),
          ),
        ],
      ),
      bottom: switch (_tab) {
        0 => Row(
          children: [
            ThumbDock(
              children: [
                IconButton(
                  tooltip: list.isLocked ? 'Unlock list' : 'Lock list',
                  onPressed: () => _toggleLock(app, list),
                  icon: Icon(
                    list.isLocked
                        ? Icons.lock_rounded
                        : Icons.lock_open_rounded,
                  ),
                ),
              ],
            ),
            const SizedBox(width: K.s2),
            Expanded(
              child: AddAction(
                label: 'Entry',
                onPressed: list.isLocked
                    ? null
                    : () => _openEntrySheet(app, list),
              ),
            ),
          ],
        ),
        1 => Row(
          children: [
            Expanded(
              child: SoftButton(
                icon: Icons.ios_share_rounded,
                label: 'Share or download',
                onPressed: () => _openShareSheet(app, list),
              ),
            ),
            const SizedBox(width: K.s2),
            Expanded(
              child: FilledButton(
                onPressed: list.isLocked
                    ? null
                    : () => _openPaymentSheet(app, list),
                child: const FittedBox(child: Text('Record payment')),
              ),
            ),
          ],
        ),
        _ => Row(
          children: [
            Expanded(
              child: SoftButton(
                icon: Icons.contacts_rounded,
                label: 'Add from contacts',
                onPressed: list.isLocked
                    ? null
                    : () => _addMembersFromContacts(app, list, members),
              ),
            ),
            const SizedBox(width: K.s2),
            Expanded(
              child: AddAction(
                label: 'Member',
                onPressed: list.isLocked
                    ? null
                    : () => _openMemberSheet(app, list),
              ),
            ),
          ],
        ),
      },
      children: [
        switch (_tab) {
          0 => _EntriesTab(
            app: app,
            list: list,
            summary: summary,
            entries: entries,
            payments: payments,
            memberMap: memberMap,
            meMemberId: meMember?.id,
            fmt: fmt,
            onAddMember: () => _openMemberSheet(app, list),
            onEditEntry: (entry) => _openEntrySheet(app, list, existing: entry),
            onDeleteEntry: (entry) async {
              if (await confirmRemoval(
                    context,
                    message: entry.linkedTransactionId == null ? null : 'Its record stays in Records. Delete that too if you did not pay this.',
                  ) &&
                  mounted) {
                app.deleteSplitEntry(list.id, entry.id);
              }
            },
          ),
          1 => _SettleUpTab(
            list: list,
            summary: summary,
            payments: payments,
            memberMap: memberMap,
            showBalance: app.showBalance,
            fmt: fmt,
            onRecordSuggested: (t) => _openPaymentSheet(
              app,
              list,
              initialFromMemberId: t.fromMemberId,
              initialToMemberId: t.toMemberId,
              initialAmountPaise: t.amountPaise,
            ),
            onContributeKitty: (kitty) =>
                _openPaymentSheet(app, list, initialToMemberId: kitty.id),
            onEditPayment: (payment) =>
                _openPaymentSheet(app, list, existing: payment),
            onDeletePayment: (payment) async {
              if (await confirmRemoval(
                    context,
                    title: 'Delete this payment?',
                    message: payment.linkedTransactionId == null
                        ? 'The amount counts as unpaid in this list again.'
                        : 'The amount counts as unpaid in this list again. Its record stays in Records, so delete that too if the money never moved.',
                  ) &&
                  mounted) {
                app.deleteSplitPayment(list.id, payment.id);
              }
            },
          ),
          _ => _MembersTab(
            list: list,
            members: members,
            summary: summary,
            payments: payments,
            memberMap: memberMap,
            fmt: fmt,
            onCreateKitty: () =>
                _openMemberSheet(app, list, initialIsKitty: true),
            onContributeKitty: (kitty) =>
                _openPaymentSheet(app, list, initialToMemberId: kitty.id),
            onEditMember: (member) =>
                _openMemberSheet(app, list, existing: member),
            onToggleArchiveMember: (member) => app.archiveSplitMember(
              list.id,
              member.id,
              archived: !member.archived,
            ),
          ),
        },
      ],
    );
  }
}

class _EntriesTab extends StatefulWidget {
  const _EntriesTab({
    required this.app,
    required this.list,
    required this.summary,
    required this.entries,
    required this.payments,
    required this.memberMap,
    required this.meMemberId,
    required this.fmt,
    required this.onAddMember,
    required this.onEditEntry,
    required this.onDeleteEntry,
  });

  final AppController app;
  final AppList list;
  final SplitListSummary summary;
  final List<ListEntry> entries;
  final List<ListPayment> payments;
  final Map<String, ListMember> memberMap;
  final String? meMemberId;
  final String Function(int paise, {bool signed}) fmt;
  final VoidCallback onAddMember;
  final ValueChanged<ListEntry> onEditEntry;
  final ValueChanged<ListEntry> onDeleteEntry;

  @override
  State<_EntriesTab> createState() => _EntriesTabState();
}

class _EntriesTabState extends State<_EntriesTab> {
  var _filter = 'All';

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final list = widget.list;
    final summary = widget.summary;
    final entries = widget.entries;
    final memberMap = widget.memberMap;
    final meMemberId = widget.meMemberId;
    final fmt = widget.fmt;
    final alone =
        entries.isEmpty &&
        memberMap.values.where((m) => !m.archived).length < 2;

    final hasRefunds = entries.any((e) => e.isRefund);
    final filterOptions = <String>[
      'All',
      if (meMemberId != null) 'Paid by me',
      if (summary.hasUnassignedPayers) 'Payer needed',
      if (hasRefunds) 'Refunds',
    ];
    final activeFilter = filterOptions.contains(_filter) ? _filter : 'All';
    final recordedShares = friendPaidUnsettledShares(
      list: list,
      meMemberId: meMemberId,
      entries: entries,
      sharesForEntry: app.sharesForEntry,
      payments: widget.payments,
    );
    final visibleEntries = entries.where((e) {
      if (activeFilter == 'Paid by me') return e.payerMemberId == meMemberId;
      if (activeFilter == 'Payer needed') return e.needsPayer;
      if (activeFilter == 'Refunds') return e.isRefund;
      return true;
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (summary.hasUnassignedPayers) ...[
          const SizedBox(height: K.s2),
          Notice(
            '${summary.unassignedEntries.length} ${summary.unassignedEntries.length == 1 ? 'entry needs' : 'entries need'} a payer before locking or settling.',
            tone: K.noticeWarn,
          ),
          if (activeFilter != 'Payer needed')
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(
                onPressed: () => setState(() => _filter = 'Payer needed'),
                child: const Text('Review entries without a payer'),
              ),
            ),
        ],
        if (list.isLocked) ...[
          const SizedBox(height: K.s2),
          const Notice(
            'List is locked for final settlement. Unlock to edit entries.',
          ),
        ],
        if (recordedShares.isNotEmpty) ...[
          const SizedBox(height: K.s3),
          Container(
            padding: const EdgeInsets.all(K.s3),
            decoration: BoxDecoration(
              color: K.soft,
              borderRadius: BorderRadius.circular(K.rMd),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('Your recorded share', style: K.title),
                const SizedBox(height: 2),
                Text(
                  'Friend-paid, not settled yet. Info only — not added to Spending.',
                  style: K.small,
                ),
                const SizedBox(height: K.s2),
                for (final row in recordedShares)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: AdaptivePair(
                      primary: Text(
                        '${monthYear(row.month)} · ${row.category}',
                        style: K.body,
                      ),
                      secondary: MoneyLabel(
                        app.showBalance ? fmt(row.amountPaise) : K.masked,
                        style: K.amount,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (alone) ...[
          const SizedBox(height: K.s3),
          FilledButton.icon(
            onPressed: list.isLocked ? null : widget.onAddMember,
            icon: const Icon(Icons.person_add_alt_1_rounded),
            label: const Text('Add people'),
          ),
        ],
        if (filterOptions.length > 1 &&
            (entries.length >= 2 || activeFilter != 'All')) ...[
          const SizedBox(height: K.s2),
          PillChoices(
            options: filterOptions,
            selected: activeFilter,
            onSelected: (v) => setState(() => _filter = v),
          ),
        ],
        const SizedBox(height: K.s3),
        if (entries.isEmpty)
          EmptyState(
            title: alone ? 'Only you so far' : 'No split entries yet',
            message: alone
                ? 'Add the people you are splitting with, then the expenses.'
                : 'Add shared expenses or refunds with friends.',
          )
        else if (visibleEntries.isEmpty)
          const EmptyState(
            title: 'No matching entries',
            message: 'Try switching the filter above.',
          )
        else
          for (final entry in visibleEntries) ...[
            _SplitEntryCard(
              entry: entry,
              payer: entry.payerMemberId == null
                  ? null
                  : memberMap[entry.payerMemberId!],
              shares: app.sharesForEntry(entry.id),
              meMemberId: meMemberId,
              locked: list.isLocked,
              showBalance: app.showBalance,
              fmt: fmt,
              onTap: list.isLocked ? null : () => widget.onEditEntry(entry),
              onDelete: list.isLocked
                  ? null
                  : () => widget.onDeleteEntry(entry),
            ),
          ],
      ],
    );
  }
}

class _SummaryMetric extends StatelessWidget {
  const _SummaryMetric({
    required this.label,
    required this.value,
    this.valueColor,
  });

  final String label;
  final String value;
  final Color? valueColor;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: K.small),
      const SizedBox(height: 2),
      MoneyLabel(value, style: K.h3.copyWith(color: valueColor)),
    ],
  );
}

class _SplitEntryCard extends StatelessWidget {
  const _SplitEntryCard({
    required this.entry,
    required this.payer,
    required this.shares,
    required this.meMemberId,
    required this.locked,
    required this.showBalance,
    required this.fmt,
    this.onTap,
    this.onDelete,
  });

  final ListEntry entry;
  final ListMember? payer;
  final List<ListEntryShare> shares;
  final String? meMemberId;
  final bool locked;
  final bool showBalance;
  final String Function(int paise, {bool signed}) fmt;
  final VoidCallback? onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final dateText = fullDate(entry.date);
    final myShare = meMemberId == null
        ? null
        : shares.where((s) => s.memberId == meMemberId).firstOrNull;
    final subtitleParts = <String>[
      dateText,
      if (payer != null) 'Paid by ${payer!.isMe ? 'you' : payer!.name}',
      if (myShare != null && myShare.sharePaise > 0)
        'Your share ${fmt(myShare.sharePaise)}',
    ];
    final isForeign = entry.currencyCode.toUpperCase() != 'INR';
    final large = AdaptivePair.isLarge(context);
    final amount = MoneyLabel(
      entry.isRefund ? '-${fmt(entry.amountPaise)}' : fmt(entry.amountPaise),
      style: K.amount.copyWith(color: entry.isRefund ? K.positive : K.text),
    );

    return PressInk(
      onTap: onTap,
      borderRadius: BorderRadius.circular(K.rSm),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(K.rowPad, K.s3, 0, K.s3),
        child: Row(
          children: [
            CategoryCircle(entry.category),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: K.s1,
                    runSpacing: K.s1,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(entry.title, style: K.title),
                      if (entry.isRefund) KBadge('Refund', tone: K.badgeGreen),
                      if (entry.needsPayer)
                        KBadge('Payer needed', tone: K.badgeAmber),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(subtitleParts.join(' · '), style: K.small),
                  if (large) ...[const SizedBox(height: K.s1), amount],
                  if (isForeign) ...[
                    const SizedBox(height: 2),
                    Text(
                      showBalance
                          ? '${formatCurrencyMinor(entry.currencyCode, entry.originalMinor)} @ ${formatExchangeRateMicros(entry.rateToInrMicros)}'
                          : '${entry.currencyCode} ${K.masked}',
                      style: K.small.copyWith(color: K.muted),
                    ),
                  ],
                ],
              ),
            ),
            if (!large) ...[const SizedBox(width: K.s2), amount],
            if (!locked && onDelete != null)
              IconButton(
                tooltip: 'Delete entry',
                onPressed: onDelete,
                icon: Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: K.muted,
                ),
              )
            else
              const SizedBox(width: K.rowPad),
          ],
        ),
      ),
    );
  }
}

/// A member's initial on a colour of their own.
/// "Arun, then an arrow, then You".
class _FromTo extends StatelessWidget {
  const _FromTo(this.from, this.to);
  final String from, to;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        TextSpan(text: from),
        WidgetSpan(
          alignment: PlaceholderAlignment.middle,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6),
            child: Icon(Icons.arrow_forward_rounded, size: 17, color: K.muted),
          ),
        ),
        TextSpan(text: to),
      ],
    ),
    style: K.title,
    semanticsLabel: '$from to $to',
  );
}

class _SettleUpTab extends StatelessWidget {
  const _SettleUpTab({
    required this.list,
    required this.summary,
    required this.payments,
    required this.memberMap,
    required this.showBalance,
    required this.fmt,
    required this.onRecordSuggested,
    required this.onContributeKitty,
    required this.onEditPayment,
    required this.onDeletePayment,
  });

  final AppList list;
  final SplitListSummary summary;
  final List<ListPayment> payments;
  final Map<String, ListMember> memberMap;
  final bool showBalance;
  final String Function(int paise, {bool signed}) fmt;
  final ValueChanged<SuggestedTransfer> onRecordSuggested;
  final ValueChanged<ListMember> onContributeKitty;
  final ValueChanged<ListPayment> onEditPayment;
  final ValueChanged<ListPayment> onDeletePayment;

  @override
  Widget build(BuildContext context) {
    final kittyBalances = summary.memberBalances
        .where((b) => b.member.isKitty)
        .toList();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (kittyBalances.isNotEmpty) ...[
          _KittyPoolSection(
            list: list,
            kittyBalances: kittyBalances,
            payments: payments,
            memberMap: memberMap,
            fmt: fmt,
            onContribute: onContributeKitty,
          ),
          const SizedBox(height: K.s3),
        ],
        const SectionTitle('Balances'),
        for (final (i, bal) in summary.memberBalances.indexed)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: K.rowPad,
              vertical: K.s2,
            ),
            child: Row(
              children: [
                PersonCircle(bal.member.name, index: i),
                const SizedBox(width: 14),
                Expanded(
                  child: AdaptivePair(
                    primary: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _MemberName(bal.member),
                        const SizedBox(height: 2),
                        Text(
                          'Paid ${fmt(bal.paidPaise)} · Share ${fmt(bal.sharePaise)}',
                          style: K.small,
                        ),
                      ],
                    ),
                    secondary: MoneyLabel(
                      bal.netPaise > 0
                          ? 'Owed ${fmt(bal.netPaise)}'
                          : bal.netPaise < 0
                          ? 'Owes ${fmt(-bal.netPaise)}'
                          : 'Settled',
                      style: K.title.copyWith(
                        color: bal.netPaise > 0
                            ? K.positive
                            : bal.netPaise < 0
                            ? K.destructive
                            : K.muted,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        const SizedBox(height: K.s2),
        const SectionTitle('Suggested transfers'),
        const SizedBox(height: K.s2),
        if (summary.hasUnassignedPayers)
          Notice(
            'Assign a payer to all entries to finalize transfers.',
            tone: K.noticeWarn,
          )
        else if (summary.suggestedTransfers.isEmpty)
          Notice('Everyone is settled up.', tone: K.badgeGreen)
        else
          for (final t in summary.suggestedTransfers) ...[
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: K.rowPad,
                vertical: K.s2,
              ),
              child: AdaptivePair(
                primary: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _FromTo(t.fromLabel, t.toLabel),
                    if (t.toUpiId != null) ...[
                      const SizedBox(height: 2),
                      PressInk(
                        borderRadius: BorderRadius.circular(K.rXs),
                        onTap: () async {
                          await Clipboard.setData(
                            ClipboardData(text: t.toUpiId!),
                          );
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(content: Text('Copied ${t.toUpiId}')),
                          );
                        },
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: Text(
                                'UPI: ${t.toUpiId}',
                                style: K.small.copyWith(color: K.blue.fg),
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.copy_rounded,
                              size: 13,
                              color: K.blue.fg,
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                secondary: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: MoneyLabel(fmt(t.amountPaise), style: K.amount),
                    ),
                    const SizedBox(width: K.s2),
                    RowActions(
                      strong: true,
                      children: [
                        TextButton(
                          onPressed: list.isLocked
                              ? null
                              : () => onRecordSuggested(t),
                          child: const Text('Record'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        if (payments.isNotEmpty) ...[
          const SizedBox(height: K.s3),
          const SectionTitle('Recorded payments'),
          for (final p in payments) ...[
            PressInk(
              borderRadius: BorderRadius.circular(K.rSm),
              onTap: list.isLocked ? null : () => onEditPayment(p),
              child: Padding(
                padding: EdgeInsets.fromLTRB(
                  K.rowPad,
                  K.s2,
                  list.isLocked ? K.rowPad : 0,
                  K.s2,
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _FromTo(
                            memberMap[p.fromMemberId]?.name ?? 'Member',
                            memberMap[p.toMemberId]?.name ?? 'Member',
                          ),
                          const SizedBox(height: 2),
                          Text(
                            [
                              fullDate(p.date),
                              if (p.note.isNotEmpty) p.note,
                              if (p.linkedTransactionId != null) 'In ledger',
                            ].join(' · '),
                            style: K.small,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: K.s2),
                    MoneyLabel(fmt(p.amountPaise), style: K.amount),
                    if (!list.isLocked)
                      IconButton(
                        tooltip: 'Delete payment',
                        onPressed: () => onDeletePayment(p),
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 19,
                          color: K.faint,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ],
    );
  }
}

class _MembersTab extends StatelessWidget {
  const _MembersTab({
    required this.list,
    required this.members,
    required this.summary,
    required this.payments,
    required this.memberMap,
    required this.fmt,
    required this.onCreateKitty,
    required this.onContributeKitty,
    required this.onEditMember,
    required this.onToggleArchiveMember,
  });

  final AppList list;
  final List<ListMember> members;
  final SplitListSummary summary;
  final List<ListPayment> payments;
  final Map<String, ListMember> memberMap;
  final String Function(int paise, {bool signed}) fmt;
  final VoidCallback onCreateKitty;
  final ValueChanged<ListMember> onContributeKitty;
  final ValueChanged<ListMember> onEditMember;
  final ValueChanged<ListMember> onToggleArchiveMember;

  @override
  Widget build(BuildContext context) {
    final kittyBalances = summary.memberBalances
        .where((b) => b.member.isKitty)
        .toList();
    final hasActiveKitty = members.any((m) => m.isKitty && !m.archived);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(
          'Members',
          note: '${members.where((m) => !m.archived).length}',
        ),
        for (final (i, m) in members.indexed)
          Padding(
            padding: const EdgeInsets.fromLTRB(K.rowPad, K.s2, 0, K.s2),
            child: Row(
              children: [
                PersonCircle(m.name, index: i),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _MemberName(m),
                      if ((m.upiId ?? '').isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text('UPI: ${m.upiId}', style: K.small),
                      ],
                      if (m.leftAt != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          'Active ${fullDate(m.joinedAt)} to ${fullDate(m.leftAt!)}',
                          style: K.small,
                        ),
                      ],
                    ],
                  ),
                ),
                if (!list.isLocked) ...[
                  IconButton(
                    tooltip: 'Edit member',
                    onPressed: () => onEditMember(m),
                    icon: const Icon(Icons.edit_outlined, size: 20),
                  ),
                  if (!m.isMe)
                    IconButton(
                      tooltip: m.archived ? 'Restore member' : 'Archive member',
                      onPressed: () => onToggleArchiveMember(m),
                      icon: Icon(
                        m.archived
                            ? Icons.unarchive_outlined
                            : Icons.archive_outlined,
                        size: 20,
                      ),
                    ),
                ],
              ],
            ),
          ),
        if (kittyBalances.isNotEmpty) ...[
          const SizedBox(height: K.s3),
          _KittyPoolSection(
            list: list,
            kittyBalances: kittyBalances,
            payments: payments,
            memberMap: memberMap,
            fmt: fmt,
            onContribute: onContributeKitty,
          ),
        ],
        if (!hasActiveKitty && !list.isLocked) ...[
          const SizedBox(height: K.s2),
          MenuRow(
            icon: Icons.savings_rounded,
            title: 'Add kitty pool',
            subtitle: 'Collect money first, then spend from it.',
            onTap: onCreateKitty,
          ),
        ],
      ],
    );
  }
}

/// A member's name with what sets them apart.
class _MemberName extends StatelessWidget {
  const _MemberName(this.m);
  final ListMember m;

  @override
  Widget build(BuildContext context) {
    final couple = (m.coupleUnitId ?? '').trim();
    return Wrap(
      spacing: K.s1,
      runSpacing: K.s1,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(m.name, style: K.title),
        if (m.label != m.name) KBadge('You', tone: K.blue),
        if (m.isKitty) KBadge('Kitty', tone: K.lilac),
        if (couple.isNotEmpty) KBadge('Couple: $couple', tone: K.sage),
        if (m.archived) KBadge('Archived', tone: K.badgeAmber),
      ],
    );
  }
}

String _money(int paise, {bool signed = false}) =>
    money(paise, signed: signed, showPaise: paise % 100 != 0);

/// The colour of split lists.
const splitListTint = Color(0xff1f6d8c);

String _minorToEditable(String code, int minorUnits) {
  final digits = currencyMinorDigits(code);
  if (digits == 0) return '$minorUnits';
  final divisor = _pow10(digits);
  final whole = minorUnits ~/ divisor;
  final frac = minorUnits % divisor;
  return frac == 0
      ? '$whole'
      : '$whole.${frac.toString().padLeft(digits, '0')}';
}

int? _parseMinor(String code, String input) {
  final text = input.replaceAll(',', '').trim();
  final digits = currencyMinorDigits(code);
  if (digits == 0) {
    if (!RegExp(r'^\d{1,9}$').hasMatch(text)) return null;
    final val = int.parse(text);
    return val > 0 ? val : null;
  }
  final m = RegExp('^(\\d{1,9})(?:\\.(\\d{1,$digits}))?\$').firstMatch(text);
  if (m == null) return null;
  final whole = int.parse(m.group(1)!);
  final frac = int.parse((m.group(2) ?? '').padRight(digits, '0'));
  final minor = whole * _pow10(digits) + frac;
  return minor > 0 ? minor : null;
}

int _pow10(int exp) {
  var result = 1;
  for (var i = 0; i < exp; i++) {
    result *= 10;
  }
  return result;
}

class _SplitEntryFormPage extends StatefulWidget {
  const _SplitEntryFormPage({
    required this.app,
    required this.list,
    this.existing,
  });

  final AppController app;
  final AppList list;
  final ListEntry? existing;

  @override
  State<_SplitEntryFormPage> createState() => _SplitEntryFormPageState();
}

class _SplitItemDraft {
  _SplitItemDraft({
    required this.name,
    required this.amount,
    required this.participantIds,
  });

  final TextEditingController name;
  final TextEditingController amount;
  final Set<String> participantIds;

  void dispose() {
    name.dispose();
    amount.dispose();
  }
}

class _SplitEntryFormPageState extends State<_SplitEntryFormPage> {
  bool _edited = false;
  final _formKey = GlobalKey<FormState>();
  final _shareBalanceKey = GlobalKey();
  bool _shareTotalRejected = false;
  late final TextEditingController _title;
  late final TextEditingController _inrAmount;
  late final TextEditingController _foreignAmount;
  late final TextEditingController _rate;
  late final TextEditingController _note;
  late final TextEditingController _tax;
  late final TextEditingController _tip;
  late final TextEditingController _discount;

  late ListEntryKind _kind;
  String? _refundOfEntryId;
  String? _linkedTransactionId;
  late String _currency;
  late String _payerMemberId;
  late String _category;
  bool _categoryMissing = false;
  late DateTime _date;
  late SplitMode _splitMode;
  final Set<String> _selectedIds = {};
  final Map<String, TextEditingController> _memberValueControllers = {};
  final List<_SplitItemDraft> _itemDrafts = [];

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    final members = widget.app.membersForList(widget.list.id);
    final me = members.where((m) => m.isMe).firstOrNull;
    _kind = e?.kind ?? ListEntryKind.expense;
    _refundOfEntryId = e?.refundOfEntryId;
    _linkedTransactionId = e?.linkedTransactionId;
    _currency = e?.currencyCode ?? widget.list.currency;
    _payerMemberId = e?.payerMemberId ?? me?.id ?? '';
    _category = e?.category ?? '';
    _date = e?.date ?? DateTime.now();
    _splitMode = e?.splitMode ?? SplitMode.equal;

    _title = TextEditingController(text: e?.title ?? '');
    _inrAmount = TextEditingController(
      text: e != null && _currency == 'INR'
          ? editableRupees(e.amountPaise)
          : '',
    );
    _foreignAmount = TextEditingController(
      text: e != null && _currency != 'INR'
          ? _minorToEditable(_currency, e.originalMinor)
          : '',
    );
    _rate = TextEditingController(
      text: e != null && _currency != 'INR'
          ? formatExchangeRateMicros(e.rateToInrMicros)
          : '1',
    );
    _note = TextEditingController(text: e?.note ?? '');
    _tax = TextEditingController(
      text: e != null && e.taxPaise > 0 ? editableRupees(e.taxPaise) : '',
    );
    _tip = TextEditingController(
      text: e != null && e.tipPaise > 0 ? editableRupees(e.tipPaise) : '',
    );
    _discount = TextEditingController(
      text: e != null && e.discountPaise > 0
          ? editableRupees(e.discountPaise)
          : '',
    );

    final existingShares = e == null
        ? const <ListEntryShare>[]
        : widget.app.sharesForEntry(e.id);
    final shareMap = {for (final s in existingShares) s.memberId: s};

    for (final m in members) {
      final share = shareMap[m.id];
      final included = e == null
          ? (!m.archived && !m.isKitty && m.isActiveOn(_date))
          : (share != null && share.included);
      if (included) _selectedIds.add(m.id);
      _memberValueControllers[m.id] = TextEditingController(
        text: _initialMemberInputText(m.id, share),
      );
    }

    if (e != null) {
      for (final item in widget.app.entryItemsForEntry(e.id)) {
        _itemDrafts.add(
          _SplitItemDraft(
            name: TextEditingController(text: item.name),
            amount: TextEditingController(
              text: item.amountPaise > 0
                  ? editableRupees(item.amountPaise)
                  : '',
            ),
            participantIds: {...item.participantMemberIds},
          ),
        );
      }
    }
    if (_splitMode == SplitMode.item && _itemDrafts.isEmpty) {
      _addEmptyItemDraft();
    }
  }

  void _addEmptyItemDraft() {
    _itemDrafts.add(
      _SplitItemDraft(
        name: TextEditingController(),
        amount: TextEditingController(),
        participantIds: {..._selectedIds},
      ),
    );
  }

  String _initialMemberInputText(String memberId, ListEntryShare? share) {
    if (share == null) return _splitMode == SplitMode.shares ? '1' : '';
    return switch (_splitMode) {
      SplitMode.exact =>
        share.sharePaise > 0 ? editableRupees(share.sharePaise) : '',
      SplitMode.percent =>
        share.inputValue > 0 ? _minorToEditable('USD', share.inputValue) : '',
      SplitMode.shares => '${share.inputValue > 0 ? share.inputValue : 1}',
      SplitMode.equal || SplitMode.item => '',
    };
  }

  @override
  void dispose() {
    _title.dispose();
    _inrAmount.dispose();
    _foreignAmount.dispose();
    _rate.dispose();
    _note.dispose();
    _tax.dispose();
    _tip.dispose();
    _discount.dispose();
    for (final c in _memberValueControllers.values) {
      c.dispose();
    }
    for (final d in _itemDrafts) {
      d.dispose();
    }
    super.dispose();
  }

  int _computedItemsNetPaise() {
    var sum = 0;
    for (final item in _itemDrafts) {
      sum += parseRupees(item.amount.text, allowZero: true) ?? 0;
    }
    final tax = parseRupees(_tax.text, allowZero: true) ?? 0;
    final tip = parseRupees(_tip.text, allowZero: true) ?? 0;
    final discount = parseRupees(_discount.text, allowZero: true) ?? 0;
    return sum + tax + tip - discount;
  }

  void _syncAmountFromItemsIfInr() {
    if (_splitMode != SplitMode.item ||
        _currency != 'INR' ||
        _linkedTransactionId != null) {
      return;
    }
    final net = _computedItemsNetPaise();
    if (net > 0) {
      _inrAmount.text = editableRupees(net);
    }
  }

  Future<void> _pickPersonalExpense(List<ListMember> allMembers) async {
    final picked = await showModalBottomSheet<LedgerTransaction>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      sheetAnimationStyle: sheetStyleOf(context),
      builder: (_) => _PickExpenseSheet(app: widget.app),
    );
    if (picked == null || !mounted) return;
    final me = allMembers.where((m) => m.isMe).firstOrNull;
    setState(() {
      _linkedTransactionId = picked.id;
      _kind = ListEntryKind.expense;
      _currency = 'INR';
      _title.text = picked.title;
      _date = picked.date;
      _category = picked.category;
      _categoryMissing = false;
      _inrAmount.text = editableRupees(picked.amountPaise);
      if (me != null) _payerMemberId = me.id;
      final active = allMembers
          .where((m) => !m.archived && !m.isKitty && m.isActiveOn(picked.date))
          .map((m) => m.id)
          .toList();
      _selectedIds
        ..clear()
        ..addAll(
          active.isNotEmpty
              ? active
              : allMembers
                    .where((m) => !m.archived && !m.isKitty)
                    .map((m) => m.id),
        );
    });
  }

  int? _computedOriginalMinor() => _currency == 'INR'
      ? parseRupees(_inrAmount.text)
      : _parseMinor(_currency, _foreignAmount.text);

  int? _computedRateMicros() =>
      _currency == 'INR' ? 1000000 : parseExchangeRateMicros(_rate.text);

  int? _computedInrPaise() {
    final minor = _computedOriginalMinor();
    final rate = _computedRateMicros();
    if (minor == null || rate == null) return null;
    if (_currency == 'INR') return minor;
    return convertToInrPaise(
      originalMinor: minor,
      currencyCode: _currency,
      rateToInrMicros: rate,
    );
  }

  int? _memberShare(String text) =>
      parseRupees(text, allowZero: _splitMode == SplitMode.exact);

  ({int difference, bool canUseEqual})? _shareBalance(
    int? inrPaise,
    List<ListMember> sharing,
  ) {
    final percent = _splitMode == SplitMode.percent;
    if (_kind != ListEntryKind.expense ||
        (!percent && _splitMode != SplitMode.exact) ||
        inrPaise == null ||
        inrPaise <= 0 ||
        sharing.isEmpty) {
      return null;
    }
    final values = <int>[];
    for (final member in sharing) {
      final text = _memberValueControllers[member.id]?.text.trim() ?? '';
      final value = text.isEmpty ? 0 : _memberShare(text);
      if (value == null) return null;
      values.add(value);
    }
    final difference =
        (percent ? 10000 : inrPaise) -
        values.fold<int>(0, (total, value) => total + value);
    final truncatedEqual = 10000 ~/ sharing.length;
    return (
      difference: difference,
      canUseEqual:
          percent &&
          difference > 0 &&
          truncatedEqual > 0 &&
          values.every((value) => value == truncatedEqual),
    );
  }

  String _shareBalanceMessage(int difference) {
    final amount = difference.abs();
    final fraction = amount % 100;
    final percent = switch (fraction) {
      0 => '${amount ~/ 100}',
      _ when fraction % 10 == 0 => '${amount ~/ 100}.${fraction ~/ 10}',
      _ => editableRupees(amount),
    };
    final formatted = _splitMode == SplitMode.percent
        ? '$percent%'
        : money(amount);
    return difference > 0 ? '$formatted left to share' : '$formatted too much';
  }

  void _rejectShareTotal(String message) {
    setState(() => _shareTotalRejected = true);
    FocusManager.instance.primaryFocus?.unfocus();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final line = _shareBalanceKey.currentContext;
      if (line == null) return;
      Scrollable.ensureVisible(line, alignment: 0.25);
      SemanticsService.sendAnnouncement(
        View.of(line),
        message,
        Directionality.of(line),
      );
    });
  }

  void _switchMode(SplitMode next, List<ListMember> members) {
    setState(() {
      _splitMode = next;
      _shareTotalRejected = false;
      for (final m in members) {
        final ctrl = _memberValueControllers[m.id];
        if (ctrl == null) continue;
        if (next == SplitMode.shares && ctrl.text.trim().isEmpty) {
          ctrl.text = '1';
        }
      }
      if (next == SplitMode.item) {
        if (_itemDrafts.isEmpty) _addEmptyItemDraft();
        _syncAmountFromItemsIfInr();
      }
    });
  }

  String _modeLabel(SplitMode mode) => switch (mode) {
    SplitMode.equal => 'Equal',
    SplitMode.exact => 'Exact',
    SplitMode.percent => 'Percent',
    SplitMode.shares => 'Shares',
    SplitMode.item => 'Items',
  };

  @override
  Widget build(BuildContext context) {
    final allMembers = widget.app.membersForList(widget.list.id);
    final entries = widget.app.entriesForList(widget.list.id);
    final refundable = entries
        .where((e) => !e.isRefund && e.id != widget.existing?.id)
        .toList();
    if (_kind == ListEntryKind.refund &&
        _refundOfEntryId == null &&
        refundable.isNotEmpty) {
      _refundOfEntryId = refundable.first.id;
    }

    final visibleMembers = [
      for (final m in allMembers)
        if ((!m.archived && !m.isKitty) ||
            _selectedIds.contains(m.id) ||
            m.id == _payerMemberId)
          m,
    ];
    final payerMembers = [
      for (final m in allMembers)
        if (!m.archived || m.id == _payerMemberId) m,
    ];
    final previewInr = _computedInrPaise();
    final sharing = visibleMembers
        .where((m) => _selectedIds.contains(m.id))
        .toList();
    final balance = _shareBalance(previewInr, sharing);
    final difference = balance?.difference;
    if (difference == 0 || _kind != ListEntryKind.expense) {
      _shareTotalRejected = false;
    }
    final balanceMessage = difference == null || difference == 0
        ? null
        : _shareBalanceMessage(difference);

    void save() {
      final valid = _formKey.currentState?.validate() ?? false;
      if (balanceMessage != null) {
        _rejectShareTotal(balanceMessage);
        return;
      }
      if (!valid) return;
      if (_category.trim().isEmpty) {
        setState(() => _categoryMissing = true);
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Choose a category.')),
        );
        return;
      }
      final originalMinor = _computedOriginalMinor();
      final rateMicros = _computedRateMicros();
      final inrPaise = _computedInrPaise();
      if (originalMinor == null ||
          rateMicros == null ||
          inrPaise == null ||
          inrPaise <= 0) {
        return;
      }

      final participants = _splitMode == SplitMode.item
          ? visibleMembers.where((m) => !m.isKitty).toList()
          : sharing;
      final inputValues = <String, int>{};
      final itemInputs =
          <
            ({String name, int amountPaise, List<String> participantMemberIds})
          >[];
      var taxPaise = 0;
      var tipPaise = 0;
      var discountPaise = 0;

      if (_kind == ListEntryKind.expense) {
        if (participants.isEmpty) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(content: Text('Select at least one participant.')),
          );
          return;
        }
        if (_splitMode == SplitMode.item) {
          taxPaise = parseRupees(_tax.text, allowZero: true) ?? 0;
          tipPaise = parseRupees(_tip.text, allowZero: true) ?? 0;
          discountPaise = parseRupees(_discount.text, allowZero: true) ?? 0;
          for (var i = 0; i < _itemDrafts.length; i++) {
            final draft = _itemDrafts[i];
            final amt = parseRupees(draft.amount.text, allowZero: true);
            if (amt == null || amt <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Enter a positive amount for item ${i + 1}.'),
                ),
              );
              return;
            }
            final tagged = draft.participantIds
                .where((id) => participants.any((p) => p.id == id))
                .toList();
            if (tagged.isEmpty) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Tag at least one member for item ${i + 1}.'),
                ),
              );
              return;
            }
            itemInputs.add((
              name: draft.name.text.trim().isEmpty
                  ? 'Item ${i + 1}'
                  : draft.name.text.trim(),
              amountPaise: amt,
              participantMemberIds: tagged,
            ));
          }
          final net = _computedItemsNetPaise();
          if (net <= 0) {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(
                content: Text('Items total minus discount must be positive.'),
              ),
            );
            return;
          }
        } else if (_splitMode == SplitMode.exact ||
            _splitMode == SplitMode.percent) {
          for (final p in participants) {
            final val = _memberShare(_memberValueControllers[p.id]?.text ?? '');
            if (val == null) {
              final message = _splitMode == SplitMode.percent
                  ? 'Enter a positive percentage for ${p.name}.'
                  : 'Enter a valid share for ${p.name}.';
              ScaffoldMessenger.of(context)
                  .showSnackBar(SnackBar(content: Text(message)));
              return;
            }
            inputValues[p.id] = val;
          }
        } else if (_splitMode == SplitMode.shares) {
          for (final p in participants) {
            final w = int.tryParse(
              (_memberValueControllers[p.id]?.text ?? '').trim(),
            );
            if (w == null || w <= 0) {
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text('Enter whole shares (1+) for ${p.name}.'),
                ),
              );
              return;
            }
            inputValues[p.id] = w;
          }
        }
      }

      final payerId = _payerMemberId.isEmpty ? null : _payerMemberId;
      if (widget.existing == null) {
        final created = widget.app.addSplitEntry(
          listId: widget.list.id,
          title: _title.text,
          date: _date,
          category: _category,
          note: _note.text,
          kind: _kind,
          refundOfEntryId: _kind == ListEntryKind.refund
              ? _refundOfEntryId
              : null,
          payerMemberId: payerId,
          originalMinor: originalMinor,
          currencyCode: _currency,
          rateToInrMicros: rateMicros,
          mode: _splitMode,
          participants: participants,
          inputValues: inputValues,
          items: itemInputs,
          taxPaise: taxPaise,
          tipPaise: tipPaise,
          discountPaise: discountPaise,
          linkedTransactionId: _linkedTransactionId,
        );
        if (created != null) Navigator.pop(context, true);
      } else {
        final ok = widget.app.updateSplitEntry(
          listId: widget.list.id,
          entryId: widget.existing!.id,
          title: _title.text,
          date: _date,
          category: _category,
          note: _note.text,
          kind: _kind,
          refundOfEntryId: _kind == ListEntryKind.refund
              ? _refundOfEntryId
              : null,
          payerMemberId: payerId,
          originalMinor: originalMinor,
          currencyCode: _currency,
          rateToInrMicros: rateMicros,
          mode: _splitMode,
          participants: participants,
          inputValues: inputValues,
          items: itemInputs,
          taxPaise: taxPaise,
          tipPaise: tipPaise,
          discountPaise: discountPaise,
        );
        if (ok) Navigator.pop(context, true);
      }
    }

    // What each person pays when everyone shares equally.
    final equal =
        _splitMode == SplitMode.equal &&
            (previewInr ?? 0) > 0 &&
            sharing.isNotEmpty
        ? allocateByWeights(
            totalPaise: previewInr!,
            participants: sharing,
            weights: {for (final m in sharing) m.id: 1},
            payerMemberId: _payerMemberId.isEmpty ? null : _payerMemberId,
          )
        : const <String, int>{};

    final currency = SheetSelectField<String>(
      value: _currency,
      labelText: 'Currency',
      options: [
        for (final code in supportedCurrencyCodes)
          SheetSelectOption(value: code, label: code),
      ],
      onChanged: _linkedTransactionId != null
          ? null
          : (v) {
              if (v == null || v == _currency) return;
              setState(() {
                _currency = v;
                if (_currency != 'INR' && _rate.text.trim().isEmpty) {
                  _rate.text = '1';
                }
              });
            },
    );

    return FormPage(
      formKey: _formKey,
      title: widget.existing == null ? 'Add split entry' : 'Edit split entry',
      subtitle: null,
      saveLabel: widget.existing == null ? 'Add entry' : 'Save changes',
      onSave: save,
      hasEdits: _edited,
      onChanged: () => setState(() => _edited = true),
      hero: refundable.isEmpty || _linkedTransactionId != null
          ? null
          : Segmented<ListEntryKind>(
              options: const {
                ListEntryKind.expense: 'Expense',
                ListEntryKind.refund: 'Refund',
              },
              value: _kind,
              onChanged: (choice) => setState(() {
                _kind = choice;
                if (_kind == ListEntryKind.refund && _refundOfEntryId == null) {
                  _refundOfEntryId = refundable.first.id;
                }
              }),
            ),
      children: [
        if (_kind == ListEntryKind.refund) ...[
          SheetSelectField<String>(
            value: _refundOfEntryId,
            labelText: 'Refund against',
            options: [
              for (final e in refundable)
                SheetSelectOption(
                  value: e.id,
                  label: '${e.title} (${money(e.amountPaise)})',
                ),
            ],
            onChanged: (v) {
              if (v != null) setState(() => _refundOfEntryId = v);
            },
          ),
          const SizedBox(height: K.s3),
        ],
        TextFormField(
          controller: _title,
          autofocus: widget.existing == null,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(
            labelText: 'Title',
            hintText: 'Dinner, Cab, Hotel...',
          ),
          validator: (v) => (v ?? '').trim().isEmpty ? 'Enter a title' : null,
        ),
        const SizedBox(height: K.s3),
        if (_currency == 'INR')
          AdaptivePair(
            top: true,
            primary: currency,
            secondary: AmountField(
              controller: _inrAmount,
              labelText: 'Amount',
              enabled: _linkedTransactionId == null,
              onChanged: (_) => setState(() {}),
              validator: positiveRupees('Enter a positive amount'),
            ),
          )
        else ...[
          currency,
          const SizedBox(height: K.s3),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: TextFormField(
                  controller: _foreignAmount,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: '$_currency amount'),
                  validator: (v) => _parseMinor(_currency, v ?? '') == null
                      ? 'Enter a valid $_currency amount'
                      : null,
                ),
              ),
              const SizedBox(width: K.s3),
              Expanded(
                child: TextFormField(
                  controller: _rate,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  onChanged: (_) => setState(() {}),
                  decoration: InputDecoration(labelText: '1 $_currency in ₹'),
                  validator: (v) => parseExchangeRateMicros(v ?? '') == null
                      ? 'Enter a positive rate'
                      : null,
                ),
              ),
            ],
          ),
          if (previewInr != null && previewInr > 0) ...[
            const SizedBox(height: K.s2),
            Notice('Converted INR: ${money(previewInr)}'),
          ],
        ],
        const SizedBox(height: K.s3),
        SheetSelectField<String>(
          value: _payerMemberId,
          labelText: 'Paid by',
          options: [
            const SheetSelectOption(
              value: '',
              label: 'Assign later (payer needed)',
            ),
            for (final m in payerMembers)
              SheetSelectOption(
                value: m.id,
                label: m.isKitty ? '${m.name} (Kitty)' : m.label,
              ),
          ],
          onChanged: (v) {
            if (v != null) setState(() => _payerMemberId = v);
          },
        ),
        const SizedBox(height: K.s3),
        Row(
          children: [
            Expanded(
              child: CategoryField(
                value: _category,
                history: widget.app.transactions,
                errorText: _categoryMissing ? 'Choose a category' : null,
                onChanged: (v) => setState(() {
                  _category = v;
                  _categoryMissing = false;
                }),
              ),
            ),
            const SizedBox(width: K.s3),
            Expanded(
              child: CalendarDateField(
                label: 'Date',
                value: _date,
                onSelected: (picked) => setState(() {
                  _date = picked;
                  if (widget.existing == null) {
                    final active = allMembers
                        .where(
                          (m) =>
                              !m.archived && !m.isKitty && m.isActiveOn(picked),
                        )
                        .map((m) => m.id)
                        .toList();
                    if (active.isNotEmpty) {
                      _selectedIds
                        ..clear()
                        ..addAll(active);
                    }
                  }
                }),
              ),
            ),
          ],
        ),
        if (_kind == ListEntryKind.expense) ...[
          const SizedBox(height: K.s2),
          const SectionTitle('Split between'),
          PillChoices(
            options: const ['Equal', 'Exact', 'Percent', 'Shares', 'Items'],
            selected: _modeLabel(_splitMode),
            onSelected: (label) {
              final next = switch (label) {
                'Exact' => SplitMode.exact,
                'Percent' => SplitMode.percent,
                'Shares' => SplitMode.shares,
                'Items' => SplitMode.item,
                _ => SplitMode.equal,
              };
              _switchMode(next, visibleMembers);
            },
          ),
          const SizedBox(height: K.s2),
          if (_splitMode == SplitMode.item) ...[
            for (var i = 0; i < _itemDrafts.length; i++) ...[
              Padding(
                padding: const EdgeInsets.symmetric(vertical: K.s2),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          flex: 3,
                          child: TextFormField(
                            controller: _itemDrafts[i].name,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: InputDecoration(
                              isDense: true,
                              labelText: 'Item ${i + 1}',
                            ),
                          ),
                        ),
                        const SizedBox(width: K.s2),
                        Expanded(
                          flex: 2,
                          child: AmountField(
                            controller: _itemDrafts[i].amount,
                            labelText: 'Price',
                            onChanged: (_) =>
                                setState(_syncAmountFromItemsIfInr),
                          ),
                        ),
                        if (_itemDrafts.length > 1)
                          IconButton(
                            tooltip: 'Remove item',
                            onPressed: () => setState(() {
                              final removed = _itemDrafts.removeAt(i);
                              removed.dispose();
                              _syncAmountFromItemsIfInr();
                            }),
                            icon: const Icon(Icons.close_rounded, size: 18),
                          ),
                      ],
                    ),
                    const SizedBox(height: K.s2),
                    Wrap(
                      spacing: K.s1,
                      runSpacing: K.s1,
                      children: [
                        for (final m in visibleMembers.where((m) => !m.isKitty))
                          FilterChip(
                            label: Text(m.name),
                            selected: _itemDrafts[i].participantIds.contains(
                              m.id,
                            ),
                            onSelected: (on) => setState(() {
                              if (on) {
                                _itemDrafts[i].participantIds.add(m.id);
                              } else {
                                _itemDrafts[i].participantIds.remove(m.id);
                              }
                            }),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: K.s2),
            ],
            OutlinedButton.icon(
              onPressed: () => setState(_addEmptyItemDraft),
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('Add item'),
            ),
            const SizedBox(height: K.s2),
            Row(
              children: [
                Expanded(
                  child: AmountField(
                    controller: _tax,
                    labelText: 'Tax',
                    onChanged: (_) => setState(_syncAmountFromItemsIfInr),
                  ),
                ),
                const SizedBox(width: K.s2),
                Expanded(
                  child: AmountField(
                    controller: _tip,
                    labelText: 'Tip',
                    onChanged: (_) => setState(_syncAmountFromItemsIfInr),
                  ),
                ),
                const SizedBox(width: K.s2),
                Expanded(
                  child: AmountField(
                    controller: _discount,
                    labelText: 'Discount',
                    onChanged: (_) => setState(_syncAmountFromItemsIfInr),
                  ),
                ),
              ],
            ),
            const SizedBox(height: K.s2),
          ] else
            for (final m in visibleMembers) ...[
              Row(
                children: [
                  Expanded(
                    child: CheckboxListTile(
                      controlAffinity: ListTileControlAffinity.leading,
                      value: _selectedIds.contains(m.id),
                      title: Text(m.label),
                      secondary: equal[m.id] == null
                          ? null
                          : Text(_money(equal[m.id]!), style: K.title),
                      onChanged: (checked) => setState(() {
                        if (checked == true) {
                          _selectedIds.add(m.id);
                        } else {
                          _selectedIds.remove(m.id);
                        }
                      }),
                    ),
                  ),
                  if (_splitMode != SplitMode.equal &&
                      _selectedIds.contains(m.id))
                    SizedBox(
                      width: 112,
                      child: TextFormField(
                        controller: _memberValueControllers[m.id],
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: switch (_splitMode) {
                            SplitMode.exact => '₹',
                            SplitMode.percent => '%',
                            SplitMode.shares => 'Shares',
                            SplitMode.equal || SplitMode.item => '',
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ],
          if (balanceMessage != null)
            Padding(
              key: _shareBalanceKey,
              padding: const EdgeInsets.only(top: K.s2),
              child: Row(
                children: [
                  if (_shareTotalRejected) ...[
                    Icon(
                      Icons.error_outline_rounded,
                      color: Theme.of(context).colorScheme.error,
                      size: 18,
                    ),
                    const SizedBox(width: K.s2),
                  ],
                  Expanded(
                    child: Text(
                      balanceMessage,
                      style: K.small.copyWith(
                        color: _shareTotalRejected
                            ? Theme.of(context).colorScheme.error
                            : K.muted,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          if (balance?.canUseEqual ?? false)
            Padding(
              padding: const EdgeInsets.only(top: K.s2),
              child: Align(
                alignment: AlignmentDirectional.centerStart,
                child: SoftButton(
                  label: 'Use equal split',
                  onPressed: () => _switchMode(SplitMode.equal, visibleMembers),
                ),
              ),
            ),
        ],
        const SizedBox(height: K.s3),
        TextFormField(
          controller: _note,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Note (optional)'),
        ),

        if (widget.existing == null && _kind == ListEntryKind.expense) ...[
          const SizedBox(height: K.s2),
          if (_linkedTransactionId == null)
            MenuRow(
              icon: Icons.link_rounded,
              title: 'Pick from expenses',
              subtitle: 'Split something already in Records',
              onTap: () => _pickPersonalExpense(allMembers),
            )
          else
            Notice(
              'Linked to personal expense · your share updates your spending.',
              tone: K.badgeGreen,
              leading: IconButton(
                tooltip: 'Unlink expense',
                onPressed: () => setState(() => _linkedTransactionId = null),
                icon: const Icon(Icons.close_rounded, size: 18),
              ),
            ),
        ],
      ],
    );
  }
}

class _RecordSplitPaymentSheet extends StatefulWidget {
  const _RecordSplitPaymentSheet({
    required this.app,
    required this.list,
    this.initialFromMemberId,
    this.initialToMemberId,
    this.initialAmountPaise,
    this.existing,
  });

  final AppController app;
  final AppList list;
  final String? initialFromMemberId;
  final String? initialToMemberId;
  final int? initialAmountPaise;
  final ListPayment? existing;

  @override
  State<_RecordSplitPaymentSheet> createState() =>
      _RecordSplitPaymentSheetState();
}

class _RecordSplitPaymentSheetState extends State<_RecordSplitPaymentSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _amount;
  late final TextEditingController _note;
  late String _fromMemberId;
  late String _toMemberId;
  late String _accountId;
  late DateTime _date;
  String? _error;

  /// Matched to a record that was already there, which stays as it is.
  bool get _matched =>
      widget.existing?.linkedTransactionId != null &&
      widget.app.ownRecordOfPayment(widget.existing!) == null;

  /// Members who can pay or be paid, and anyone the edited payment names.
  List<ListMember> get _members => [
    for (final m in widget.app.membersForList(widget.list.id))
      if (!m.archived ||
          m.id == widget.existing?.fromMemberId ||
          m.id == widget.existing?.toMemberId)
        m,
  ];

  /// The account on the record this payment made, kept even if since closed.
  LedgerAccount? get _recordAccount {
    final existing = widget.existing;
    final record = existing == null
        ? null
        : widget.app.ownRecordOfPayment(existing);
    if (record == null) return null;
    final ids = record.postings.map((p) => p.accountId).toSet();
    return widget.app.ledger
        .accountsFor('me')
        .where((a) => ids.contains(a.id))
        .firstOrNull;
  }

  @override
  void initState() {
    super.initState();
    final existing = widget.existing;
    if (existing != null) {
      _fromMemberId = existing.fromMemberId;
      _toMemberId = existing.toMemberId;
      _amount = TextEditingController(
        text: editableRupees(existing.amountPaise),
      );
      _note = TextEditingController(text: existing.note);
      _accountId = _recordAccount?.id ?? '';
      _date = existing.date;
      return;
    }
    _date = DateTime.now();
    final members = _members;
    final nonKitty = members.where((m) => !m.isKitty).toList();
    final preferredFrom = nonKitty.isEmpty ? members : nonKitty;
    if (widget.initialFromMemberId != null) {
      _fromMemberId = widget.initialFromMemberId!;
    } else if (widget.initialToMemberId != null) {
      _fromMemberId = preferredFrom
          .firstWhere(
            (m) => m.id != widget.initialToMemberId,
            orElse: () =>
                members.firstWhere((m) => m.id != widget.initialToMemberId),
          )
          .id;
    } else {
      _fromMemberId = preferredFrom.first.id;
    }
    _toMemberId =
        widget.initialToMemberId ??
        members.firstWhere((m) => m.id != _fromMemberId).id;
    _amount = TextEditingController(
      text: widget.initialAmountPaise != null && widget.initialAmountPaise! > 0
          ? editableRupees(widget.initialAmountPaise!)
          : '',
    );
    _note = TextEditingController();
    _accountId = '';
  }

  @override
  void dispose() {
    _amount.dispose();
    _note.dispose();
    super.dispose();
  }

  void _saveEdit(ListPayment existing, int paise, bool involvesMe) {
    try {
      final saved = widget.app.updateSplitPayment(
        listId: widget.list.id,
        paymentId: existing.id,
        fromMemberId: _fromMemberId,
        toMemberId: _toMemberId,
        amountPaise: paise,
        date: _date,
        note: _note.text,
        accountId: involvesMe && _accountId.isNotEmpty ? _accountId : null,
      );
      if (saved) {
        Navigator.pop(context, true);
      } else {
        setState(() => _error = 'This payment can no longer be changed.');
      }
    } on StateError catch (e) {
      setState(() => _error = e.message);
    }
  }

  String _memberOptionLabel(ListMember m) {
    if (m.isKitty) return '${m.name} (Kitty pool)';
    return m.label;
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final members = _members;
    final fromMember = members.where((m) => m.id == _fromMemberId).firstOrNull;
    final toMember = members.where((m) => m.id == _toMemberId).firstOrNull;
    final involvesMe = (fromMember?.isMe ?? false) || (toMember?.isMe ?? false);
    final toKitty = toMember?.isKitty ?? false;
    final accounts = widget.app
        .paymentAccountsFor('me', paying: fromMember?.isMe ?? false)
        .toList();
    final kept = _recordAccount;
    if (kept != null &&
        _fromMemberId == existing?.fromMemberId &&
        _toMemberId == existing?.toMemberId &&
        !accounts.any((a) => a.id == kept.id)) {
      accounts.add(kept);
    }
    // Swapping who pays can rule out the account picked earlier.
    if (!accounts.any((a) => a.id == _accountId)) _accountId = '';

    return SafeArea(
      child: KeyboardPadding(
        padding: const EdgeInsets.fromLTRB(K.s5, 0, K.s5, K.s5),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing != null
                      ? 'Edit payment'
                      : toKitty
                      ? 'Contribute to kitty'
                      : 'Record payment',
                  style: K.h2,
                ),
                const SizedBox(height: K.s4),
                SheetSelectField<String>(
                  value: _fromMemberId,
                  labelText: 'From',
                  options: [
                    for (final m in members)
                      if (m.id != _toMemberId)
                        SheetSelectOption(
                          value: m.id,
                          label: _memberOptionLabel(m),
                        ),
                  ],
                  onChanged: _matched
                      ? null
                      : (v) {
                          if (v != null) setState(() => _fromMemberId = v);
                        },
                ),
                const SizedBox(height: K.s3),
                SheetSelectField<String>(
                  value: _toMemberId,
                  labelText: 'To',
                  options: [
                    for (final m in members)
                      if (m.id != _fromMemberId)
                        SheetSelectOption(
                          value: m.id,
                          label: _memberOptionLabel(m),
                        ),
                  ],
                  onChanged: _matched
                      ? null
                      : (v) {
                          if (v != null) setState(() => _toMemberId = v);
                        },
                ),
                if (toKitty) ...[
                  const SizedBox(height: K.s2),
                  Notice(
                    'Adds to the shared pool. Any leftover or shortfall folds back automatically.',
                    tone: K.lilac,
                  ),
                ],
                const SizedBox(height: K.s3),
                AmountField(
                  controller: _amount,
                  labelText: 'Amount',
                  validator: positiveRupees('Enter payment amount'),
                ),
                if (_matched) ...[
                  const SizedBox(height: K.s2),
                  Notice(
                    'Matched to a record in Records. That record stays as it is.',
                    tone: K.lilac,
                  ),
                ] else if (involvesMe && accounts.isNotEmpty) ...[
                  const SizedBox(height: K.s3),
                  SheetSelectField<String>(
                    value: _accountId,
                    labelText: 'Account (optional)',
                    options: [
                      const SheetSelectOption(
                        value: '',
                        label: 'Only in this list',
                      ),
                      for (final a in accounts)
                        SheetSelectOption(
                          value: a.id,
                          label: a.name,
                          child: AccountLabel(a),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setState(() => _accountId = v);
                    },
                  ),
                  if (_accountId.isNotEmpty) ...[
                    const SizedBox(height: K.s2),
                    Notice(
                      (toMember?.isMe ?? false)
                          ? 'Records a Repayment into your account (excluded from income & spending).'
                          : 'Records an expense from your account.',
                      tone: K.badgeGreen,
                    ),
                  ] else if (kept != null) ...[
                    const SizedBox(height: K.s2),
                    Notice(
                      'Removes the record this payment made.',
                      tone: K.badgeAmber,
                    ),
                  ],
                ],
                const SizedBox(height: K.s3),
                CalendarDateField(
                  label: 'Date',
                  value: _date,
                  onSelected: (picked) => setState(() => _date = picked),
                ),
                const SizedBox(height: K.s3),
                TextFormField(
                  controller: _note,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Note (optional)',
                  ),
                ),
                if (_error case final error?) ...[
                  const SizedBox(height: K.s3),
                  Notice(error, tone: K.badgeRed),
                ],
                const SizedBox(height: K.s5),
                FilledButton(
                  onPressed: () {
                    if (!(_formKey.currentState?.validate() ?? false)) return;
                    final paise = parseRupees(_amount.text);
                    if (paise == null) return;
                    if (existing != null) {
                      _saveEdit(existing, paise, involvesMe);
                      return;
                    }
                    final payment = widget.app.recordSplitPayment(
                      listId: widget.list.id,
                      fromMemberId: _fromMemberId,
                      toMemberId: _toMemberId,
                      amountPaise: paise,
                      date: _date,
                      note: _note.text,
                      accountId: involvesMe && _accountId.isNotEmpty
                          ? _accountId
                          : null,
                    );
                    if (payment != null) Navigator.pop(context, true);
                  },
                  child: Text(
                    existing == null ? 'Save payment' : 'Save changes',
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SplitMemberFormSheet extends ConsumerStatefulWidget {
  const _SplitMemberFormSheet({
    required this.app,
    required this.listId,
    this.existing,
    this.initialIsKitty = false,
  });

  final AppController app;
  final String listId;
  final ListMember? existing;
  final bool initialIsKitty;

  @override
  ConsumerState<_SplitMemberFormSheet> createState() =>
      _SplitMemberFormSheetState();
}

class _SplitMemberFormSheetState extends ConsumerState<_SplitMemberFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _name;
  late final TextEditingController _upi;
  ({String name, String address})? _suggestedUpi;
  final _nameFocus = FocusNode();
  late final _known = widget.app.knownPeopleFor(
    together: widget.app.listById(widget.listId)?.isTogether == true,
  );

  /// Names the others in this list have.
  late final _others = [
    for (final m in widget.app.membersForList(widget.listId))
      if (!m.archived && m.id != widget.existing?.id) m.name,
  ];
  late final TextEditingController _coupleUnit;
  late bool _isKitty;
  late DateTime _joinedAt;
  DateTime? _leftAt;

  @override
  void initState() {
    super.initState();
    final e = widget.existing;
    _isKitty = e?.isKitty ?? widget.initialIsKitty;
    _name = TextEditingController(
      text: e?.name ?? (widget.initialIsKitty ? 'Trip Kitty' : ''),
    );
    _upi = TextEditingController(text: e?.upiId ?? '');
    _name.addListener(_clearOldUpiSuggestion);
    _coupleUnit = TextEditingController(text: e?.coupleUnitId ?? '');
    _joinedAt = e?.joinedAt ?? DateTime.now();
    _leftAt = e?.leftAt;
  }

  void _clearOldUpiSuggestion() {
    final suggested = _suggestedUpi;
    if (suggested == null || _name.text.trim() == suggested.name) return;
    _suggestedUpi = null;
    if (_upi.text == suggested.address) _upi.clear();
  }

  @override
  void dispose() {
    _name.dispose();
    _upi.dispose();
    _nameFocus.dispose();
    _coupleUnit.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    ref.watch(bookStateProvider);
    final partner = existing == null
        ? null
        : widget.app.partnerLinkForMember(existing);
    final canToggleKitty = existing == null || !existing.isMe;
    return SafeArea(
      child: KeyboardPadding(
        padding: const EdgeInsets.fromLTRB(K.s5, 0, K.s5, K.s5),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  existing == null ? 'Add member' : 'Edit member',
                  style: K.h2,
                ),
                if (existing != null && partner != null)
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton(
                      onPressed: () {
                        if (widget.app.linkSplitMemberToPartner(
                          widget.listId,
                          existing.id,
                          partner.id,
                        )) {
                          Navigator.pop(context, true);
                        }
                      },
                      child: Text('This is ${partner.name}'),
                    ),
                  ),
                const SizedBox(height: K.s4),
                TextFormField(
                  controller: _name,
                  focusNode: _nameFocus,
                  autofocus: existing == null,
                  textCapitalization: TextCapitalization.words,
                  decoration: InputDecoration(
                    labelText: 'Name',
                    hintText: 'Arun, Divya, Trip Kitty...',
                    suffixIcon: ContactPickerIconButton(
                      onPressed: () async {
                        final picked = await pickContactName(
                          context,
                          ref.read(deviceServicesProvider),
                        );
                        if (picked != null && mounted) {
                          setState(() => _name.text = picked);
                        }
                      },
                    ),
                  ),
                  validator: (v) {
                    final name = (v ?? '').trim();
                    if (name.isEmpty) return 'Enter a name';
                    final partner = existing == null
                        ? widget.app.existingSplitPartnerName(
                            widget.listId,
                            name,
                          )
                        : null;
                    if (partner != null) return '$partner is already a member.';
                    return _others.any(
                          (o) => o.toLowerCase() == name.toLowerCase(),
                        )
                        ? 'Someone here already has this name'
                        : null;
                  },
                ),
                PeopleSuggestions(
                  controller: _name,
                  focusNode: _nameFocus,
                  known: [for (final p in _known) p.name],
                  skip: _others,
                  enabled: !_isKitty,
                  onPicked: (name) => setState(() {
                    _name.text = name;
                    final upi = _known
                        .where((p) => p.name == name)
                        .firstOrNull
                        ?.upiId;
                    if (upi != null && _upi.text.trim().isEmpty) {
                      _suggestedUpi = (name: name, address: upi);
                      _upi.text = upi;
                    }
                  }),
                ),
                const SizedBox(height: K.s3),
                TextFormField(
                  controller: _upi,
                  decoration: const InputDecoration(
                    labelText: 'UPI ID (optional)',
                    hintText: 'name@okaxis',
                  ),
                ),
                const SizedBox(height: K.s3),
                TextFormField(
                  controller: _coupleUnit,
                  textCapitalization: TextCapitalization.words,
                  decoration: const InputDecoration(
                    labelText: 'Couple unit (optional)',
                    hintText: 'Shared label to settle together',
                  ),
                ),
                if (canToggleKitty) ...[
                  const SizedBox(height: K.s2),
                  SwitchListTile.adaptive(
                    value: _isKitty,
                    onChanged: (v) => setState(() => _isKitty = v),
                    title: Text('Kitty / pooled fund', style: K.bodyStrong),
                    subtitle: Text(
                      'Surplus or shortfall folds back into active members.',
                      style: K.small,
                    ),
                  ),
                ],
                const SizedBox(height: K.s2),
                Row(
                  children: [
                    Expanded(
                      child: CalendarDateField(
                        label: 'Joined on',
                        value: _joinedAt,
                        onSelected: (d) => setState(() => _joinedAt = d),
                      ),
                    ),
                    const SizedBox(width: K.s3),
                    Expanded(
                      child: CalendarDateField(
                        label: 'Left on (optional)',
                        value: _leftAt,
                        initialDate: _joinedAt,
                        onSelected: (d) => setState(() => _leftAt = d),
                        onClear: () => setState(() => _leftAt = null),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: K.s5),
                FilledButton(
                  onPressed: () {
                    if (!(_formKey.currentState?.validate() ?? false)) return;
                    final couple = _coupleUnit.text.trim();
                    if (existing == null) {
                      widget.app.addSplitMember(
                        listId: widget.listId,
                        name: _name.text,
                        upiId: _upi.text,
                        isKitty: _isKitty,
                        coupleUnitId: couple.isEmpty ? null : couple,
                        joinedAt: _joinedAt,
                        leftAt: _leftAt,
                      );
                    } else {
                      final upi = _upi.text.trim();
                      widget.app.updateSplitMember(
                        existing.copyWith(
                          name: _name.text.trim(),
                          upiId: upi.isEmpty ? null : upi,
                          clearUpiId: upi.isEmpty,
                          isKitty: canToggleKitty ? _isKitty : existing.isKitty,
                          coupleUnitId: couple.isEmpty ? null : couple,
                          clearCoupleUnitId: couple.isEmpty,
                          joinedAt: _joinedAt,
                          leftAt: _leftAt,
                          clearLeftAt: _leftAt == null,
                        ),
                      );
                    }
                    Navigator.pop(context, true);
                  },
                  child: Text(existing == null ? 'Add member' : 'Save member'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PickExpenseSheet extends StatefulWidget {
  const _PickExpenseSheet({required this.app});

  final AppController app;

  @override
  State<_PickExpenseSheet> createState() => _PickExpenseSheetState();
}

class _PickExpenseSheetState extends State<_PickExpenseSheet> {
  var _query = '';

  @override
  Widget build(BuildContext context) {
    final linkedIds = widget.app.linkedPersonalTransactionIds;
    final lower = _query.trim().toLowerCase();
    final expenses = widget.app.ledger
        .transactionsFor('me')
        .where(
          (t) =>
              t.kind == TransactionKind.expense &&
              t.refundOf == null &&
              (lower.isEmpty ||
                  t.title.toLowerCase().contains(lower) ||
                  t.category.toLowerCase().contains(lower) ||
                  t.accountLabel.toLowerCase().contains(lower)),
        )
        .toList();

    return PickerSheetScaffold(
      title: Padding(
        padding: const EdgeInsets.fromLTRB(K.s4, 0, K.s4, K.s2),
        child: Text('Pick personal expense', style: K.h2),
      ),
      body: expenses.isEmpty
          ? const EmptyState(
              title: 'No matching expenses',
              message: 'Add an expense in your personal ledger first.',
            )
          : ListView.separated(
              padding: const EdgeInsets.fromLTRB(K.s4, K.s2, K.s4, K.s4),
              itemCount: expenses.length,
              separatorBuilder: (_, _) => const SizedBox(height: K.s2),
              itemBuilder: (context, index) {
                final tx = expenses[index];
                final alreadyLinked = linkedIds.contains(tx.id);
                return Material(
                  type: MaterialType.transparency,
                  child: ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: CategoryCircle(tx.category),
                    enabled: !alreadyLinked,
                    onTap: alreadyLinked
                        ? null
                        : () => Navigator.pop(context, tx),
                    title: Text(tx.title, style: K.bodyStrong),
                    subtitle: Text(
                      [
                        fullDate(tx.date),
                        tx.category,
                        tx.accountLabel,
                        if (alreadyLinked) 'Already linked',
                      ].join(' · '),
                      style: K.small,
                    ),
                    trailing: MoneyLabel(
                      widget.app.showBalance ? money(tx.amountPaise) : K.masked,
                      style: K.amount,
                    ),
                  ),
                );
              },
            ),
      bottomDock: PickerBottomDock(
        searchField: PickerSearchField(
          hintText: 'Search expenses',
          onChanged: (v) => setState(() => _query = v),
        ),
      ),
    );
  }
}

class _EditSplitListDialog extends StatefulWidget {
  const _EditSplitListDialog({required this.list});

  final AppList list;

  @override
  State<_EditSplitListDialog> createState() => _EditSplitListDialogState();
}

class _EditSplitListDialogState extends State<_EditSplitListDialog> {
  late final TextEditingController _name = TextEditingController(
    text: widget.list.name,
  );
  late var _currency = widget.list.currency;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    title: const Text('Edit list'),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _name,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'List name'),
        ),
        const SizedBox(height: K.s3),
        SheetSelectField<String>(
          value: _currency,
          labelText: 'Default currency',
          options: [
            for (final code in {_currency, ...supportedCurrencyCodes})
              SheetSelectOption(value: code, label: code),
          ],
          onChanged: (value) {
            if (value != null) setState(() => _currency = value);
          },
        ),
        const SizedBox(height: K.s2),
        Text('New entries start in this currency.', style: K.small),
      ],
    ),
    actions: [
      DialogActions(
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final next = _name.text.trim();
              if (next.isNotEmpty) {
                Navigator.pop(context, (name: next, currency: _currency));
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ],
  );
}

class _KittyPoolSection extends StatelessWidget {
  const _KittyPoolSection({
    required this.list,
    required this.kittyBalances,
    required this.payments,
    required this.memberMap,
    required this.fmt,
    required this.onContribute,
  });

  final AppList list;
  final List<MemberBalanceSummary> kittyBalances;
  final List<ListPayment> payments;
  final Map<String, ListMember> memberMap;
  final String Function(int paise, {bool signed}) fmt;
  final ValueChanged<ListMember> onContribute;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SectionTitle('Pooled kitty'),
        for (final bal in kittyBalances) ...[
          Builder(
            builder: (context) {
              final contribByMember = <String, int>{};
              var pooledPaise = 0;
              for (final p in payments) {
                if (p.toMemberId == bal.member.id) {
                  pooledPaise += p.amountPaise;
                  contribByMember[p.fromMemberId] =
                      (contribByMember[p.fromMemberId] ?? 0) + p.amountPaise;
                }
              }
              final remainingPaise = pooledPaise - bal.paidPaise;
              final contributorLines = [
                for (final entry in contribByMember.entries)
                  '${memberMap[entry.key]?.name ?? 'Member'}: ${fmt(entry.value)}',
              ];
              return Container(
                decoration: BoxDecoration(
                  color: K.soft,
                  borderRadius: BorderRadius.circular(K.rMd),
                ),
                padding: const EdgeInsets.all(K.s4),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Wrap(
                            spacing: K.s1,
                            runSpacing: K.s1,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(bal.member.name, style: K.title),
                              KBadge('Kitty', tone: K.lilac),
                            ],
                          ),
                        ),
                        if (!list.isLocked)
                          TextButton(
                            onPressed: () => onContribute(bal.member),
                            child: const Text('Contribute'),
                          ),
                      ],
                    ),
                    const SizedBox(height: K.s3),
                    Row(
                      children: [
                        Expanded(
                          child: _SummaryMetric(
                            label: 'Pooled',
                            value: fmt(pooledPaise),
                          ),
                        ),
                        Expanded(
                          child: _SummaryMetric(
                            label: 'Spent',
                            value: fmt(bal.paidPaise),
                          ),
                        ),
                        Expanded(
                          child: _SummaryMetric(
                            label: remainingPaise >= 0
                                ? 'In pool'
                                : 'Shortfall',
                            value: fmt(remainingPaise.abs()),
                            valueColor: remainingPaise >= 0
                                ? K.positive
                                : K.badgeAmber.fg,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: K.s2),
                    Text(
                      contributorLines.isEmpty
                          ? 'No contributions logged yet. Tap Contribute to record who put money into the pool.'
                          : 'Contributions: ${contributorLines.join(' · ')}',
                      style: K.small,
                    ),
                  ],
                ),
              );
            },
          ),
          const SizedBox(height: K.s2),
        ],
      ],
    );
  }
}

class _SplitShareSheet extends StatelessWidget {
  const _SplitShareSheet({
    required this.fileName,
    required this.summaryText,
    required this.onSharePdf,
    required this.onDownloadPdf,
    required this.onShareText,
    required this.onCopyText,
  });

  final String fileName;
  final String summaryText;
  final VoidCallback onSharePdf;
  final VoidCallback onDownloadPdf;
  final VoidCallback onShareText;
  final VoidCallback onCopyText;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Padding(
      padding: const EdgeInsets.fromLTRB(K.s4, 0, K.s4, K.s4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('Share or download', style: K.h2),
          const SizedBox(height: K.s1),
          Text(fileName, style: K.small),
          const SizedBox(height: K.s3),
          MenuRow(
            icon: Icons.picture_as_pdf_rounded,
            title: 'Share PDF',
            subtitle: 'Send branded statement via WhatsApp, Gmail, or any app',
            onTap: onSharePdf,
          ),
          MenuRow(
            icon: Icons.download_rounded,
            title: 'Download PDF',
            subtitle: 'Save PDF file to your device',
            onTap: onDownloadPdf,
          ),
          MenuRow(
            icon: Icons.chat_rounded,
            title: 'Share settle summary',
            subtitle: 'Send plain-text breakdown and UPI IDs',
            onTap: onShareText,
          ),
          MenuRow(
            icon: Icons.copy_rounded,
            title: 'Copy settle summary',
            subtitle: summaryText.split('\n').first,
            onTap: onCopyText,
          ),
        ],
      ),
    ),
  );
}
