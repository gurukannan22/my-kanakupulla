import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/app_controller.dart';
import '../../../domain/ledger.dart';
import '../../../domain/payment_capture.dart';
import '../../common/book_scope.dart';
import '../../common/category_picker.dart';
import '../../common/control_animation.dart';
import '../../common/empty_state.dart';
import '../../common/full_date.dart';
import '../../common/k_card.dart';
import '../../common/ledger_icons.dart';
import '../../common/section_title.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../entry_form/entry_form_screen.dart';
import '../planner/plan_presentation.dart';

/// Payments found in SMS, app alerts and bank mail that are not saved yet.
/// Each one can be saved here in one tap, or all ready ones together.
class CaptureInboxScreen extends ConsumerStatefulWidget {
  const CaptureInboxScreen({super.key});

  @override
  ConsumerState<CaptureInboxScreen> createState() => _CaptureInboxState();
}

class _CaptureInboxState extends ConsumerState<CaptureInboxScreen> {
  final _category = <String, String>{};
  final _account = <String, String>{};

  AppController get _app => ref.read(bookControllerProvider);

  void _confirm(String message, VoidCallback undo) {
    ScaffoldMessenger.of(context)
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          action: SnackBarAction(label: 'Undo', onPressed: undo),
        ),
      );
  }

  void _save(List<PaymentCapture> captures) {
    final app = _app;
    final saved = <String>[
      for (final c in captures)
        ?app.saveCapture(
          c.id,
          category: _category[c.id],
          accountId: _account[c.id],
        ),
    ];
    if (saved.isEmpty) return;
    _confirm(
      saved.length == 1 ? 'Payment saved' : '${saved.length} payments saved',
      () => app.undoSavedCaptures(saved),
    );
  }

  void _skip(PaymentCapture capture) {
    final app = _app;
    app.skipCapture(capture.id);
    _confirm('Payment skipped', () => app.reopenCapture(capture.id));
  }

  Future<void> _pickCategory(PaymentCapture capture, CaptureDraft draft) async {
    final picked = await pickCategory(
      context,
      kind: draft.kind,
      history: _app.transactions,
      selected: _category[capture.id] ?? draft.category,
    );
    if (picked != null && mounted) {
      setState(() => _category[capture.id] = picked.trim());
    }
  }

  Future<void> _pickAccount(
    PaymentCapture capture,
    List<LedgerAccount> accounts,
    String? selected,
  ) async {
    final picked = await showModalBottomSheet<String>(
      context: context,
      sheetAnimationStyle: sheetStyleOf(context),
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.only(bottom: K.s4),
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(K.pad, 0, K.pad, K.s2),
              child: Text('Account', style: K.h2),
            ),
            for (final a in accounts)
              ListTile(
                leading: Icon(ledgerAccountIcon(a)),
                title: Text(a.name),
                trailing: a.id == selected
                    ? Icon(Icons.check_rounded, color: K.green)
                    : null,
                onTap: () => Navigator.pop(context, a.id),
              ),
          ],
        ),
      ),
    );
    if (picked != null && mounted) {
      setState(() => _account[capture.id] = picked);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final waiting = app.capturesToReview;
    final ready = [
      for (final c in waiting)
        if (c.possibleDuplicateOf == null &&
            app.canSaveCapture(
              c.id,
              category: _category[c.id],
              accountId: _account[c.id],
            ))
          c,
    ];
    final auto = app.autoSavedCaptures(DateTime.now());
    return SubPage(
      title: 'To review',
      subtitle: waiting.isEmpty
          ? null
          : 'Nothing here counts until you save it.',
      children: [
        if (waiting.isEmpty)
          const EmptyState(
            icon: Icons.done_all_rounded,
            title: 'All caught up',
            message: 'New payments from bank SMS, payment apps and bank mail show up here.',
          ),
        if (ready.length > 1) ...[
          FilledButton.icon(
            onPressed: () => _save(ready),
            icon: const Icon(Icons.done_all_rounded),
            label: Text('Save ${ready.length} ready payments'),
          ),
          const SizedBox(height: K.s4),
        ],
        for (final c in waiting)
          if (app.captureDraft(c.id) case final draft?)
            Padding(
              key: ValueKey(c.id),
              padding: const EdgeInsets.only(bottom: K.s3),
              child: _card(app, c, draft),
            ),
        if (auto.isNotEmpty) ...[
          const SizedBox(height: K.s5),
          const SectionTitle(
            'Saved automatically',
            subtitle: 'Small payments to payees you use often',
          ),
          const SizedBox(height: K.s2),
          KCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final c in auto)
                  ListTile(
                    title: Text(
                      c.payeeName ?? c.payeeVpa ?? 'Payment',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Row(
                      children: [
                        Text(planAmount(c.amountPaise ?? 0), style: K.label),
                        Text(' · ${fullDate(c.txnTime)}', style: K.label),
                      ],
                    ),
                    trailing: TextButton(
                      onPressed: () =>
                          app.undoSavedCaptures([?c.transactionId]),
                      child: const Text('Undo'),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _card(AppController app, PaymentCapture c, CaptureDraft draft) {
    final category = _category[c.id] ?? draft.category;
    final accountId = _account[c.id] ?? draft.accountId;
    final inflow =
        draft.kind == TransactionKind.income ||
        draft.kind == TransactionKind.repayment ||
        draft.refundOf != null;
    // Transfers and repayments need choices only the form offers.
    final simple =
        draft.kind == TransactionKind.expense ||
        draft.kind == TransactionKind.income;
    final accounts = app.paymentAccountsFor('me', paying: !inflow).toList();
    final account = accounts.where((a) => a.id == accountId).firstOrNull;
    final canSave = app.canSaveCapture(
      c.id,
      category: _category[c.id],
      accountId: _account[c.id],
    );
    final choices = <String>{
      if (category.trim().isNotEmpty) category,
      ...draft.categories,
    }.take(3);
    void openForm() =>
        openEntryForm(context, EntryKind.expense, captureId: c.id);
    return KCard(
      borderColor: K.border,
      padding: const EdgeInsets.fromLTRB(K.s4, K.s3, K.s2, K.s3),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      draft.payee,
                      style: K.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${fullDate(draft.date)} · ${_sources(c)}',
                      style: K.label,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: K.s2),
              Icon(
                inflow ? Icons.north_west_rounded : Icons.south_east_rounded,
                size: 16,
                color: inflow ? K.income : K.expense,
              ),
              const SizedBox(width: K.s1),
              Text(planAmount(draft.amountPaise), style: K.title),
              PopupMenuButton<VoidCallback>(
                tooltip: 'More for ${draft.payee}',
                onSelected: (run) => run(),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    value: openForm,
                    child: const Text('Edit details'),
                  ),
                  PopupMenuItem(
                    value: () => _skip(c),
                    child: const Text('Skip this payment'),
                  ),
                ],
              ),
            ],
          ),
          if (c.possibleDuplicateOf != null)
            Padding(
              padding: const EdgeInsets.only(top: K.s2, right: K.s2),
              child: Text(
                'May be the same as a payment you already have.',
                style: K.label.copyWith(color: K.badgeAmber.fg),
              ),
            ),
          if (simple) ...[
            const SizedBox(height: K.s2),
            Wrap(
              spacing: K.s2,
              children: [
                for (final name in choices)
                  ChoiceChip(
                    avatar: Icon(
                      categoryIcon(name),
                      size: 18,
                      color: categoryTone(name).fg,
                    ),
                    showCheckmark: false,
                    label: Text(name),
                    selected: name == category,
                    onSelected: (_) => setState(() => _category[c.id] = name),
                  ),
                ActionChip(
                  label: Text(choices.isEmpty ? 'Choose category' : 'More'),
                  onPressed: () => _pickCategory(c, draft),
                ),
              ],
            ),
          ],
          const SizedBox(height: K.s1),
          Row(
            children: [
              if (simple)
                Expanded(
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: TextButton.icon(
                      style: TextButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: K.s1),
                      ),
                      onPressed: () => _pickAccount(c, accounts, accountId),
                      icon: const Icon(Icons.expand_more_rounded, size: 18),
                      iconAlignment: IconAlignment.end,
                      label: Text(
                        account?.name ?? 'Choose account',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                )
              else
                Expanded(
                  child: Text(
                    draft.kind == TransactionKind.transfer
                        ? 'Between your accounts'
                        : 'May settle a debt or split',
                    style: K.label,
                  ),
                ),
              const SizedBox(width: K.s2),
              if (canSave)
                FilledButton(
                  onPressed: () => _save([c]),
                  child: Text(
                    c.possibleDuplicateOf == null ? 'Save' : 'Save anyway',
                  ),
                )
              else if (!simple)
                FilledButton.tonal(
                  onPressed: openForm,
                  child: const Text('Add details'),
                )
              else
                const FilledButton(onPressed: null, child: Text('Save')),
              const SizedBox(width: K.s2),
            ],
          ),
        ],
      ),
    );
  }

  static String _sources(PaymentCapture c) => {
    for (final name in {...c.mergedFrom, c.source.name})
      switch (name) {
        'sms' => 'SMS',
        'mail' => 'Mail',
        _ => 'App alert',
      },
  }.join(' + ');
}
