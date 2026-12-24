import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/account_tile_color.dart';
import '../../common/account_identity.dart';
import '../../common/adaptive_pair.dart';
import '../../common/category_circle.dart';
import '../explore/app_features.dart';
import '../../common/ledger_icons.dart';
import '../../common/page_tint.dart';
import '../../../application/app_controller.dart';
import '../../../domain/ledger.dart';
import '../../../domain/payment_capture.dart';
import '../../common/book_scope.dart';
import '../../common/category_picker.dart';
import '../../common/control_animation.dart';
import '../../common/empty_state.dart';
import '../../common/full_date.dart';
import '../../common/section_title.dart';
import '../../common/sub_page.dart';
import '../../common/undo_snack.dart';
import '../../theme.dart';
import '../entry_form/entry_form_screen.dart';
import '../planner/plan_presentation.dart';

/// Payments found in SMS, app alerts and bank mail that are not saved yet.
/// Each one can be saved here in one tap, or all ready ones together.
class CaptureInboxScreen extends ConsumerStatefulWidget implements TintedPage {
  const CaptureInboxScreen({super.key});

  @override
  Color pageTint(BuildContext context) => AppFeature.captureInbox.color;

  @override
  ConsumerState<CaptureInboxScreen> createState() => _CaptureInboxState();
}

class _CaptureInboxState extends ConsumerState<CaptureInboxScreen> {
  final _category = <String, String>{};
  final _account = <String, String>{};

  AppController get _app => ref.read(bookControllerProvider);

  void _confirm(String message, VoidCallback undo) =>
      showUndo(ScaffoldMessenger.of(context), message, undo);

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
                contentPadding: const EdgeInsets.symmetric(horizontal: K.pad),
                leading: AccountBadge(a, size: 36, cornerMarker: false),
                title: Text(a.name),
                trailing: a.id == selected
                    ? Icon(Icons.check_rounded, color: context.tintInk)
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
      title: 'Payments to save',
      bottom: ready.length > 1
          ? FilledButton(
              onPressed: () => _save(ready),
              child: Text('Save ${ready.length} ready payments'),
            )
          : null,
      children: [
        if (waiting.isEmpty)
          const EmptyState(
            icon: Icons.done_all_rounded,
            title: 'All caught up',
            message: 'New payments from bank SMS, payment apps and bank mail show up here.',
          )
        else
          Padding(
            padding: const EdgeInsets.fromLTRB(K.rowPad, 0, K.rowPad, K.s3),
            child: Text(
              'Nothing here counts until you save it.',
              style: K.small,
            ),
          ),
        for (final c in waiting)
          if (app.captureDraft(c.id) case final draft?)
            Padding(
              key: ValueKey(c.id),
              padding: const EdgeInsets.only(bottom: 10),
              child: _card(app, c, draft),
            ),
        if (auto.isNotEmpty) ...[
          const SizedBox(height: K.s2),
          const SectionTitle(
            'Saved automatically',
            subtitle: 'Small payments to payees you use often',
          ),
          for (final c in auto) _savedRow(app, c),
        ],
      ],
    );
  }

  Widget _savedRow(AppController app, PaymentCapture c) {
    final record = app.transactions
        .where((t) => t.id == c.transactionId)
        .firstOrNull;
    return _PaymentLine(
      category: record?.category ?? '',
      title: c.payeeName ?? c.payeeVpa ?? 'Payment',
      detail: fullDate(c.txnTime),
      paise: c.amountPaise ?? 0,
      inflow: false,
      trailing: TextButton(
        onPressed: () => app.undoSavedCaptures([?c.transactionId]),
        child: const Text('Undo'),
      ),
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
    void openForm() =>
        openEntryForm(context, EntryKind.expense, captureId: c.id);
    final save = canSave || simple
        ? FilledButton(
            style: _small(context.tint, K.onTint),
            onPressed: canSave ? () => _save([c]) : null,
            child: Text(c.possibleDuplicateOf == null ? 'Save' : 'Save anyway'),
          )
        : FilledButton(
            style: _small(K.soft, K.text),
            onPressed: openForm,
            child: const Text('Add details'),
          );
    return Container(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(K.rMd),
        border: Border.all(color: K.border),
      ),
      padding: const EdgeInsets.fromLTRB(K.s3, K.s2, K.s1, K.s2),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _PaymentLine(
            category: category,
            title: draft.payee,
            detail: '${fullDate(draft.date)} · ${_sources(c)}',
            paise: draft.amountPaise,
            inflow: inflow,
            trailing: PopupMenuButton<VoidCallback>(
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
          ),
          if (c.possibleDuplicateOf != null)
            Padding(
              padding: const EdgeInsets.only(bottom: K.s1, right: K.s2),
              child: Text(
                'May be the same as a payment you already have.',
                style: K.small.copyWith(color: K.expense),
              ),
            ),
          Padding(
            padding: const EdgeInsets.only(right: K.s2),
            child: Row(
              children: [
                if (simple)
                  Expanded(
                    child: Wrap(
                      spacing: K.s2,
                      children: [
                        FilledButton(
                          style: _small(K.soft, K.text),
                          onPressed: () => _pickCategory(c, draft),
                          child: Text(
                            category.trim().isEmpty
                                ? 'Choose category'
                                : category,
                          ),
                        ),
                        FilledButton(
                          style: account == null
                              ? _small(K.soft, K.text)
                              : _small(
                                  deepTint(accountTileColor(account, 0)),
                                  K.onTint,
                                ),
                          onPressed: () => _pickAccount(c, accounts, accountId),
                          child: Text(
                            account?.name ?? 'Choose account',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Expanded(
                    child: Text(
                      draft.kind == TransactionKind.transfer
                          ? 'Between your accounts'
                          : 'May settle a debt or split',
                      style: K.small,
                    ),
                  ),
                const SizedBox(width: K.s2),
                save,
              ],
            ),
          ),
        ],
      ),
    );
  }

  static ButtonStyle _small(Color fill, Color ink) => FilledButton.styleFrom(
    backgroundColor: fill,
    foregroundColor: ink,
    minimumSize: const Size(48, 40),
    padding: const EdgeInsets.symmetric(horizontal: K.s3),
    textStyle: K.small.copyWith(fontWeight: FontWeight.w600),
    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(K.s3)),
  );

  static String _sources(PaymentCapture c) => {
    for (final name in {...c.mergedFrom, c.source.name})
      switch (name) {
        'sms' => 'SMS',
        'mail' => 'Mail',
        _ => 'App alert',
      },
  }.join(' + ');
}

/// A found payment: its category, who it went to, when, and how much.
class _PaymentLine extends StatelessWidget {
  const _PaymentLine({
    required this.category,
    required this.title,
    required this.detail,
    required this.paise,
    required this.inflow,
    required this.trailing,
  });
  final String category, title, detail;
  final int paise;
  final bool inflow;
  final Widget trailing;

  @override
  Widget build(BuildContext context) => Row(
    children: [
      CategoryCircle(category),
      const SizedBox(width: K.s3),
      Expanded(
        child: AdaptivePair(
          primary: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: K.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              const SizedBox(height: 2),
              Text(detail, style: K.small),
            ],
          ),
          secondary: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                inflow
                    ? kindIcon(TransactionKind.income)
                    : kindIcon(TransactionKind.expense),
                size: 17,
                color: inflow ? K.positive : K.text,
              ),
              const SizedBox(width: 2),
              Text(
                planAmount(paise),
                style: K.amount.copyWith(color: inflow ? K.positive : K.text),
              ),
            ],
          ),
        ),
      ),
      trailing,
    ],
  );
}
