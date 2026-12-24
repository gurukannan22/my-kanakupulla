import 'dart:async';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/auth_service.dart';
import 'package:finance_app/application/together_repository.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/domain/shared_finances.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/online_couple/online_couple_screen.dart';
import 'package:finance_app/ui/screens/online_couple/together_tab.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

class _FakeAuthService implements AuthService {
  @override
  Stream<void> get changes => const Stream.empty();

  @override
  String? get displayName => null;

  @override
  String? get email => null;

  @override
  bool get signedIn => false;

  @override
  Future<bool> signInWithGoogle() async => false;

  @override
  Future<void> signOutOthers() async {}

  @override
  Future<void> signOut() async {}
}

class _FakeTogetherRepository implements TogetherRepository {
  _FakeTogetherRepository({TogetherOverview? initial, this.joinResult = true})
    : _current = initial ?? TogetherOverview(memberId: 'me');

  TogetherOverview _current;
  bool joinResult;
  int refreshCalls = 0;
  String? lastJoinedCode;
  ({int expected, int amount})? lastSettlement;
  ({String title, int amount, bool paidByMe, int shareBps})? lastExpense;
  SharedMonthlyTotals? lastPublishedTotals;
  String? lastRemovedTotalsMonth;
  ({String title, int limit})? lastBudget;
  ({String title, int target})? lastGoal;
  ({String goalId, int amount})? lastContribution;
  bool left = false;
  Object? nextError;
  Completer<TogetherOverview>? pendingRefresh;

  @override
  TogetherOverview? get cached => _current;

  @override
  Future<TogetherOverview> refresh() async {
    refreshCalls++;
    final pending = pendingRefresh;
    if (pending != null) {
      pendingRefresh = null;
      _current = await pending.future;
    }
    return _current;
  }

  @override
  Future<void> createInvite() async {
    _current = TogetherOverview(
      memberId: _current.memberId,
      inviteCode: 'KQ7M2P',
      inviteExpiresAt: DateTime.now().add(const Duration(minutes: 10)),
    );
  }

  @override
  Future<void> cancelInvite(String code) async {
    _current = TogetherOverview(memberId: _current.memberId);
  }

  @override
  Future<bool> join(String code) async {
    lastJoinedCode = code;
    if (!joinResult) return false;
    _current = TogetherOverview(
      memberId: 'me',
      workspaceId: 'ws-1',
      partnerId: 'partner-1',
      partnerName: 'Asha',
      linkedAt: DateTime(2026, 12, 1),
    );
    return true;
  }

  @override
  Future<void> leave() async {
    left = true;
    _current = TogetherOverview(memberId: _current.memberId);
  }

  @override
  Future<void> recordExpense(
    TogetherOverview overview, {
    required String title,
    required int amountPaise,
    required bool paidByMe,
    required int shareBps,
  }) async {
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    lastExpense = (
      title: title,
      amount: amountPaise,
      paidByMe: paidByMe,
      shareBps: shareBps,
    );
    _current = TogetherOverview(
      memberId: _current.memberId,
      workspaceId: _current.workspaceId,
      partnerId: _current.partnerId,
      partnerName: _current.partnerName,
      linkedAt: _current.linkedAt,
      expenses: [
        ..._current.expenses,
        SharedExpense(
          title: title,
          date: DateTime.now(),
          amountPaise: amountPaise,
          ownerId: 'me',
          payerId: paidByMe ? 'me' : (_current.partnerId ?? 'partner-1'),
          ownerShareBps: shareBps,
        ),
      ],
      repayments: _current.repayments,
      summaries: _current.summaries,
      budgets: _current.budgets,
      goals: _current.goals,
    );
  }

  @override
  Future<void> settle(int expectedPaise, int amountPaise) async {
    if (nextError != null) {
      final err = nextError!;
      nextError = null;
      throw err;
    }
    lastSettlement = (expected: expectedPaise, amount: amountPaise);
    _current = TogetherOverview(
      memberId: _current.memberId,
      workspaceId: _current.workspaceId,
      partnerId: _current.partnerId,
      partnerName: _current.partnerName,
      linkedAt: _current.linkedAt,
      expenses: _current.expenses,
      repayments: [
        ..._current.repayments,
        (
          payerId: expectedPaise < 0
              ? 'me'
              : (_current.partnerId ?? 'partner-1'),
          amountPaise: amountPaise,
        ),
      ],
      summaries: _current.summaries,
      budgets: _current.budgets,
      goals: _current.goals,
    );
  }

  @override
  Future<void> publishTotals(
    String workspaceId,
    SharedMonthlyTotals totals, {
    required bool replace,
  }) async {
    lastPublishedTotals = totals;
    _current = TogetherOverview(
      memberId: _current.memberId,
      workspaceId: _current.workspaceId,
      partnerId: _current.partnerId,
      partnerName: _current.partnerName,
      linkedAt: _current.linkedAt,
      expenses: _current.expenses,
      repayments: _current.repayments,
      summaries: [
        ..._current.summaries.where(
          (s) => !(s.ownerId == totals.ownerId && s.month == totals.month),
        ),
        totals,
      ],
      budgets: _current.budgets,
      goals: _current.goals,
    );
  }

  @override
  Future<void> removeTotals(String workspaceId, String month) async {
    lastRemovedTotalsMonth = month;
    _current = TogetherOverview(
      memberId: _current.memberId,
      workspaceId: _current.workspaceId,
      partnerId: _current.partnerId,
      partnerName: _current.partnerName,
      linkedAt: _current.linkedAt,
      expenses: _current.expenses,
      repayments: _current.repayments,
      summaries: _current.summaries
          .where((s) => !(s.ownerId == _current.memberId && s.month == month))
          .toList(),
      budgets: _current.budgets,
      goals: _current.goals,
    );
  }

  @override
  Future<void> addBudget(
    String workspaceId,
    String title,
    int limitPaise,
  ) async {
    lastBudget = (title: title, limit: limitPaise);
    _current = TogetherOverview(
      memberId: _current.memberId,
      workspaceId: _current.workspaceId,
      partnerId: _current.partnerId,
      partnerName: _current.partnerName,
      linkedAt: _current.linkedAt,
      expenses: _current.expenses,
      repayments: _current.repayments,
      summaries: _current.summaries,
      budgets: [
        ..._current.budgets,
        (id: 'budget-new', title: title, limitPaise: limitPaise),
      ],
      goals: _current.goals,
    );
  }

  @override
  Future<void> addGoal(
    String workspaceId,
    String title,
    int targetPaise,
  ) async {
    lastGoal = (title: title, target: targetPaise);
    _current = TogetherOverview(
      memberId: _current.memberId,
      workspaceId: _current.workspaceId,
      partnerId: _current.partnerId,
      partnerName: _current.partnerName,
      linkedAt: _current.linkedAt,
      expenses: _current.expenses,
      repayments: _current.repayments,
      summaries: _current.summaries,
      budgets: _current.budgets,
      goals: [
        ..._current.goals,
        (
          id: 'goal-new',
          ownerId: _current.memberId,
          title: title,
          savedPaise: 0,
          targetPaise: targetPaise,
        ),
      ],
    );
  }

  @override
  Future<void> contribute(String goalId, int amountPaise) async {
    lastContribution = (goalId: goalId, amount: amountPaise);
    _current = TogetherOverview(
      memberId: _current.memberId,
      workspaceId: _current.workspaceId,
      partnerId: _current.partnerId,
      partnerName: _current.partnerName,
      linkedAt: _current.linkedAt,
      expenses: _current.expenses,
      repayments: _current.repayments,
      summaries: _current.summaries,
      budgets: _current.budgets,
      goals: [
        for (final g in _current.goals)
          if (g.id == goalId)
            (
              id: g.id,
              ownerId: g.ownerId,
              title: g.title,
              savedPaise: g.savedPaise + amountPaise,
              targetPaise: g.targetPaise,
            )
          else
            g,
      ],
    );
  }

  void _with({List<SharedBudget>? budgets, List<SharedGoal>? goals}) {
    _current = TogetherOverview(
      memberId: _current.memberId,
      workspaceId: _current.workspaceId,
      partnerId: _current.partnerId,
      partnerName: _current.partnerName,
      linkedAt: _current.linkedAt,
      expenses: _current.expenses,
      repayments: _current.repayments,
      summaries: _current.summaries,
      budgets: budgets ?? _current.budgets,
      goals: goals ?? _current.goals,
    );
  }

  @override
  Future<void> updateBudget(String id, String title, int limitPaise) async =>
      _with(
        budgets: [
          for (final b in _current.budgets)
            b.id == id ? (id: id, title: title, limitPaise: limitPaise) : b,
        ],
      );

  @override
  Future<void> removeBudget(String id) async =>
      _with(budgets: [..._current.budgets.where((b) => b.id != id)]);

  @override
  Future<void> updateGoal(String id, String title, int targetPaise) async =>
      _with(
        goals: [
          for (final g in _current.goals)
            g.id == id
                ? (
                    id: id,
                    ownerId: g.ownerId,
                    title: title,
                    savedPaise: g.savedPaise,
                    targetPaise: targetPaise,
                  )
                : g,
        ],
      );

  @override
  Future<void> removeGoal(String id) async =>
      _with(goals: [..._current.goals.where((g) => g.id != id)]);
}

Future<void> _mountTab(
  WidgetTester tester, {
  TogetherRepository? repo,
  AuthService? auth,
}) async {
  kUseGoogleFonts = false;
  final app = AppController(repo: DemoRepository());
  addTearDown(app.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        togetherRepositoryProvider.overrideWithValue(repo),
        authServiceProvider.overrideWithValue(auth),
      ],
      child: BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: const Scaffold(body: TogetherTab()),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _scrollTo(WidgetTester tester, Finder target) async {
  if (target.evaluate().isNotEmpty) {
    await tester.ensureVisible(target.first);
    await tester.pumpAndSettle();
    if (target.hitTestable().evaluate().isNotEmpty) return;
  }
  final scrollable = find.byWidgetPredicate(
    (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
  );
  for (var i = 0; i < 12 && target.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(scrollable.first, const Offset(0, -240));
    await tester.pumpAndSettle();
  }
  for (var i = 0; i < 12 && target.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(scrollable.first, const Offset(0, 240));
    await tester.pumpAndSettle();
  }
}

void main() {
  testWidgets(
    'partner invitation stays usable with large text and a keyboard',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      tester.platformDispatcher.textScaleFactorTestValue = 2;
      addTearDown(tester.view.reset);
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      final repo = _FakeTogetherRepository();
      await _mountTab(tester, repo: repo);
      await _scrollTo(tester, find.text('Join partner'));
      await _scrollTo(tester, find.text('Join partner'));
      await tester.tap(find.text('Join partner'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, '01O');
      await tester.ensureVisible(find.text('Join'));
      await tester.tap(find.text('Join'));
      await tester.pumpAndSettle();
      expect(find.textContaining('6-character code'), findsOneWidget);
      expect(repo.lastJoinedCode, isNull);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'TogetherTab renders clear states when unavailable or signed out',
    (tester) async {
      await _mountTab(tester);
      expect(find.text('Together is unavailable'), findsOneWidget);
      expect(find.text('How Together works'), findsOneWidget);

      await _mountTab(tester, auth: _FakeAuthService());
      expect(find.text('Plan finances together'), findsOneWidget);
      expect(find.text('Sign in with Google'), findsOneWidget);
    },
  );

  testWidgets('invite, copy, cancel, and join partner code validation flow', (
    tester,
  ) async {
    final copied = <String>[];
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied.add((call.arguments as Map)['text'] as String);
        }
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        null,
      ),
    );

    final repo = _FakeTogetherRepository(joinResult: false);
    await _mountTab(tester, repo: repo);
    expect(find.byType(AppBar), findsNothing);
    expect(find.text('Link with a partner'), findsOneWidget);

    await tester.tap(find.text('Generate invitation'));
    await tester.pumpAndSettle();
    expect(find.text('KQ7-M2P'), findsOneWidget);

    await tester.tap(find.text('Copy code'));
    await tester.pumpAndSettle();
    expect(copied, ['KQ7-M2P']);
    expect(find.text('Invitation code copied'), findsOneWidget);

    // Cancelling Join dialog must not trigger a wasted repository refresh.
    final refreshesBeforeCancel = repo.refreshCalls;
    await _scrollTo(tester, find.text('Join partner'));
    await _scrollTo(tester, find.text('Join partner'));
    await tester.tap(find.text('Join partner'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(repo.refreshCalls, refreshesBeforeCancel);

    // Invalid code fails validation inline without calling repo.join.
    await _scrollTo(tester, find.text('Join partner'));
    await tester.tap(find.text('Join partner'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, '01O');
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.textContaining('6-character code'), findsOneWidget);
    expect(repo.lastJoinedCode, isNull);

    // Lowercase/spaced input normalizes and shows rejection banner when backend rejects.
    await tester.enterText(find.byType(TextField).last, 'kq7 m2p');
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(repo.lastJoinedCode, 'KQ7M2P');
    expect(
      find.textContaining('Invalid or expired code, or too many attempts'),
      findsOneWidget,
    );

    // Succeeds when join returns true.
    repo.joinResult = true;
    await _scrollTo(tester, find.text('Join partner'));
    await tester.tap(find.text('Join partner'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'KQ7-M2P');
    await tester.tap(find.text('Join'));
    await tester.pumpAndSettle();
    expect(find.text('With Asha'), findsOneWidget);
    expect(find.textContaining('Linked since'), findsOneWidget);
  });

  testWidgets('shared budgets and own goals can be changed and deleted', (
    tester,
  ) async {
    final repo = _FakeTogetherRepository(
      initial: TogetherOverview(
        memberId: 'me',
        workspaceId: 'ws-1',
        partnerId: 'partner-1',
        partnerName: 'Asha',
        budgets: const [(id: 'b', title: 'Household', limitPaise: 80000)],
        goals: const [
          (
            id: 'mine',
            ownerId: 'me',
            title: 'Trip',
            savedPaise: 50000,
            targetPaise: 100000,
          ),
          (
            id: 'theirs',
            ownerId: 'partner-1',
            title: 'Laptop',
            savedPaise: 0,
            targetPaise: 50000,
          ),
        ],
      ),
    );
    await _mountTab(tester, repo: repo);

    await _scrollTo(tester, find.text('Household'));
    await tester.tap(find.text('Household'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, '900');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(repo.cached!.budgets.single, (
      id: 'b',
      title: 'Household',
      limitPaise: 90000,
    ));

    await _scrollTo(tester, find.text('Household'));
    await tester.tap(find.text('Household'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    expect(find.text('Delete Household?'), findsOneWidget);
    expect(repo.cached!.budgets, hasLength(1));
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(repo.cached!.budgets, isEmpty);

    // Only the partner who added a goal can change it.
    await _scrollTo(tester, find.text('Edit'));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).last, '400');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(find.text('₹500 is already saved'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).last, '2000');
    await tester.tap(find.text('Save changes'));
    await tester.pumpAndSettle();
    expect(repo.cached!.goals.first.targetPaise, 200000);

    await _scrollTo(tester, find.text('Edit'));
    await tester.tap(find.text('Edit'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Delete'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    expect(repo.cached!.goals.single.id, 'theirs');
  });

  testWidgets(
    'linked overview supports settlement, budgets, goals, totals, errors, non-blocking refresh, and leaving',
    (tester) async {
      final now = DateTime.now();
      final repo = _FakeTogetherRepository(
        initial: TogetherOverview(
          memberId: 'me',
          workspaceId: 'ws-1',
          partnerId: 'partner-1',
          partnerName: 'Asha',
          linkedAt: DateTime(2026, 12, 1),
          expenses: [
            SharedExpense(
              title: 'Dinner',
              date: now,
              amountPaise: 100000,
              ownerId: 'me',
              payerId: 'me',
              ownerShareBps: 5000,
            ),
          ],
          budgets: const [
            (id: 'b-house', title: 'Household', limitPaise: 80000),
          ],
          goals: const [
            (
              id: 'g-active',
              ownerId: 'me',
              title: 'Emergency fund',
              savedPaise: 50000,
              targetPaise: 100000,
            ),
            (
              id: 'g-done',
              ownerId: 'partner-1',
              title: 'Laptop',
              savedPaise: 50000,
              targetPaise: 50000,
            ),
          ],
        ),
      );
      await _mountTab(tester, repo: repo);

      // Partner & net balance + budget overage + reached goal badge.
      expect(find.text('With Asha'), findsOneWidget);
      expect(find.text('Asha owes you'), findsOneWidget);
      expect(find.text('₹500'), findsOneWidget);
      // The tile at the top and the budget itself.
      expect(find.text('Over ₹200'), findsNWidgets(2));
      expect(find.text('Reached'), findsOneWidget);

      // Non-blocking refresh keeps existing content visible while loading.
      final completer = Completer<TogetherOverview>();
      repo.pendingRefresh = completer;
      await tester.tap(find.byTooltip('Refresh shared space'));
      await tester.pump();
      expect(find.byType(LinearProgressIndicator), findsWidgets);
      expect(find.text('With Asha'), findsOneWidget);
      completer.complete(repo.cached!);
      await tester.pumpAndSettle();

      // Reached goal cannot open contribution dialog; active goal can.
      await _scrollTo(tester, find.text('Laptop'));
      await tester.tap(find.text('Laptop'));
      await tester.pumpAndSettle();
      expect(find.text('Contribute to Laptop'), findsNothing);

      await _scrollTo(tester, find.text('Contribute'));
      await tester.tap(find.text('Contribute'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextFormField).last, '250');
      await tester.tap(find.text('Record'));
      await tester.pumpAndSettle();
      expect(repo.lastContribution, (goalId: 'g-active', amount: 25000));

      // Shared totals publish and remove.
      await _scrollTo(tester, find.text('Share my monthly totals'));
      await tester.tap(find.text('Share my monthly totals'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Share totals'));
      await tester.pumpAndSettle();
      expect(repo.lastPublishedTotals, isNotNull);
      expect(find.text('Stop sharing totals'), findsOneWidget);
      await tester.tap(find.text('Stop sharing totals'));
      await tester.pumpAndSettle();
      expect(repo.lastRemovedTotalsMonth, isNotNull);

      // Error handling surfaces TogetherFailure without losing content.
      repo.nextError = const TogetherFailure(
        'Shared balance changed. Refreshing latest records.',
      );
      await _scrollTo(tester, find.text('Record settlement'));
      await tester.tap(find.text('Record settlement'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record'));
      await tester.pumpAndSettle();
      expect(
        find.text('Shared balance changed. Refreshing latest records.'),
        findsOneWidget,
      );

      // Successful full settlement settles balance to All settled.
      await _scrollTo(tester, find.text('Record settlement'));
      await tester.tap(find.text('Record settlement'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Record'));
      await tester.pumpAndSettle();
      expect(repo.lastSettlement, (expected: 50000, amount: 50000));
      expect(find.text('All settled'), findsOneWidget);

      // Leaving requires confirmation; cancelling keeps linked, confirming closes.
      await _scrollTo(tester, find.text('Leave shared space'));
      await tester.tap(find.text('Leave shared space'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(repo.left, isFalse);

      await tester.tap(find.text('Leave shared space'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Leave'));
      await tester.pumpAndSettle();
      expect(repo.left, isTrue);
      expect(find.text('Link with a partner'), findsOneWidget);
    },
  );

  testWidgets('OnlineCoupleScreen constructor remains compatible standalone', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final repo = _FakeTogetherRepository();
    await tester.pumpWidget(
      ProviderScope(
        child: BookScope(
          controller: AppController(repo: DemoRepository()),
          child: MaterialApp(
            theme: buildTheme(),
            home: Scaffold(body: OnlineCoupleScreen(repository: repo)),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Link with a partner'), findsOneWidget);
  });
}
