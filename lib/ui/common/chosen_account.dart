import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/app_controller.dart';
import '../../domain/ledger.dart';
import '../theme.dart';
import 'account_tile_color.dart';
import 'book_scope.dart';
import 'control_animation.dart';
import 'page_tint.dart';
import 'press_scale.dart';

/// The account Home and Records are showing, or null for all of them.
final chosenAccountProvider = NotifierProvider<ChosenAccount, String?>(
  ChosenAccount.new,
  dependencies: [bookControllerProvider],
);

class ChosenAccount extends Notifier<String?> {
  @override
  String? build() {
    ref.watch(bookControllerProvider);
    return null;
  }

  void choose(String? id) => state = id;
}

/// Whether the owner is ticking records in Records; Back ends that first.
final pickingRecordsProvider = NotifierProvider<PickingRecords, bool>(
  PickingRecords.new,
);

class PickingRecords extends Notifier<bool> {
  @override
  bool build() => false;

  void set(bool on) => state = on;
}

bool isCreditCardAccount(LedgerAccount a) =>
    a.kind == AccountKind.liability &&
    (a.icon == 'card' || a.cardDetails != null);

/// Any money owed that is not a credit card: loan accounts, gold pledges and
/// liabilities saved under another type.
bool isLoanAccount(LedgerAccount a) =>
    a.kind == AccountKind.liability && !isCreditCardAccount(a);

/// Bank, wallet and cash accounts, then credit cards: what people pay from.
List<LedgerAccount> everydayAccounts(AppController app) {
  final all = app.activeAccounts.where(
    (a) =>
        !app.isMatured(a) && !app.isInvestmentHolding(a) && !isLoanAccount(a),
  );
  return [
    ...all.where((a) => !isCreditCardAccount(a)),
    ...all.where(isCreditCardAccount),
  ];
}

/// The account [id] names, while it is still one of [everydayAccounts].
LedgerAccount? chosenAccount(AppController app, String? id) =>
    everydayAccounts(app).where((a) => a.id == id).firstOrNull;

/// The colour of a page about [account].
Color accountPageColor(AppController app, LedgerAccount account) {
  final shown = app.accounts.where((a) => !app.isMatured(a)).toList();
  final index = shown.indexWhere((a) => a.id == account.id);
  return homeAccountTileColor(account, index < 0 ? 0 : index);
}

/// The colour of the account [id] names, or slate once it is gone. For a
/// route about to be built, which has no ref of its own.
Color accountTintById(BuildContext context, String id) {
  final app = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(bookControllerProvider);
  final account = app.accounts.where((a) => a.id == id).firstOrNull;
  return account == null ? PageTint.slate : accountPageColor(app, account);
}

/// A record opens in the colour of the account it touched first.
Color recordTint(BuildContext context, LedgerTransaction t) {
  final own = t.postings
      .where((p) => p.amountPaise < 0)
      .followedBy(t.postings)
      .map((p) => p.accountId);
  final app = ProviderScope.containerOf(
    context,
    listen: false,
  ).read(bookControllerProvider);
  for (final id in own) {
    if (app.accounts.any((a) => a.id == id && a.isFinancialAccount)) {
      return accountTintById(context, id);
    }
  }
  return allAccountsColor(app);
}

/// The colour of a page about every account.
Color allAccountsColor(AppController app) =>
    app.together ? PageTint.together : PageTint.slate;

/// Every account as a pill on the coloured header; the chosen one is white.
class AccountPills extends ConsumerStatefulWidget {
  const AccountPills({super.key});

  @override
  ConsumerState<AccountPills> createState() => _AccountPillsState();
}

class _AccountPillsState extends ConsumerState<AccountPills> {
  final _chosen = GlobalKey();

  void _reveal() => WidgetsBinding.instance.addPostFrameCallback((_) {
    final pill = _chosen.currentContext;
    if (pill == null || !pill.mounted) return;
    Scrollable.ensureVisible(
      pill,
      alignment: .3,
      duration: MediaQuery.disableAnimationsOf(pill)
          ? Duration.zero
          : kSnapDuration,
      curve: kSnapCurve,
    );
  });

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    ref.listen(chosenAccountProvider, (_, _) => _reveal());
    final chosen = chosenAccount(app, ref.watch(chosenAccountProvider));
    final accounts = everydayAccounts(app);
    // Two cards from one bank often share a name; the last digits tell them apart.
    final names = <String, int>{};
    for (final a in accounts) {
      names.update(a.name, (n) => n + 1, ifAbsent: () => 1);
    }
    String label(LedgerAccount a) => switch (a.cardDetails?.lastFour) {
      final digits? when names[a.name]! > 1 => '${a.name} ••$digits',
      _ => a.name,
    };
    Widget pill(String text, String? id, bool on) => Semantics(
      key: on ? _chosen : null,
      button: true,
      selected: on,
      child: PressInk(
        borderRadius: BorderRadius.circular(K.rPill),
        onTap: () {
          HapticFeedback.selectionClick();
          ref.read(chosenAccountProvider.notifier).choose(id);
        },
        child: Padding(
          padding: const EdgeInsets.only(right: K.s2),
          child: Center(
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : kSnapDuration,
              constraints: const BoxConstraints(minHeight: 38, maxWidth: 200),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: on ? K.onTint : K.onTintTrack,
                borderRadius: BorderRadius.circular(K.rPill),
              ),
              child: Text(
                text,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: K.bodyStrong.copyWith(
                  fontSize: 14.5,
                  color: on ? context.tint : K.onTint,
                ),
              ),
            ),
          ),
        ),
      ),
    );
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.only(left: K.pad),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              pill('All', null, chosen == null),
              for (final a in accounts)
                pill(label(a), a.id, a.id == chosen?.id),
            ],
          ),
        ),
      ),
    );
  }
}

/// A sideways swipe on [child] moves to the account beside the chosen one.
class AccountSwipe extends ConsumerWidget {
  const AccountSwipe({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context, WidgetRef ref) => GestureDetector(
    onHorizontalDragEnd: (drag) {
      final speed = drag.primaryVelocity ?? 0;
      if (speed.abs() < 300) return;
      final app = ref.read(bookControllerProvider);
      final ids = [null, for (final a in everydayAccounts(app)) a.id];
      final now = chosenAccount(app, ref.read(chosenAccountProvider))?.id;
      final next = ids.indexOf(now) + (speed < 0 ? 1 : -1);
      if (next < 0 || next >= ids.length) return;
      HapticFeedback.selectionClick();
      ref.read(chosenAccountProvider.notifier).choose(ids[next]);
    },
    child: child,
  );
}
