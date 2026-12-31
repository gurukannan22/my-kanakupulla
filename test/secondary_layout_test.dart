import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/data/demo_repository.dart';
import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/together_repository.dart';
import 'package:finance_app/domain/shared_finances.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/domain/budget.dart';
import 'package:finance_app/domain/debt.dart';
import 'package:finance_app/domain/gold_loan.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/screens/record_editor/transaction_details.dart';
import 'package:finance_app/ui/screens/add_sheet/add_sheet.dart';
import 'package:finance_app/ui/screens/budget_editor/budget_editor.dart';
import 'package:finance_app/ui/screens/budgets/budgets_screen.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/screens/add_goal/add_goal_screen.dart';
import 'package:finance_app/ui/screens/data_controls/data_controls.dart';
import 'package:finance_app/ui/screens/debt_form/debt_form_page.dart';
import 'package:finance_app/ui/screens/debts/debts_screen.dart';
import 'package:finance_app/ui/screens/gold_loans/gold_loans_screen.dart';
import 'package:finance_app/ui/screens/goals/goals_screen.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/screens/accounts/accounts_screen.dart';
import 'package:finance_app/ui/screens/month_plan/month_plan_screen.dart';
import 'package:finance_app/ui/screens/more/more_screen.dart';
import 'package:finance_app/ui/screens/online_couple/online_couple_screen.dart';
import 'package:finance_app/ui/screens/online_couple/together_tab.dart';
import 'package:finance_app/ui/screens/plan_editor/plan_editor.dart';
import 'package:finance_app/ui/screens/planner/plan_hub.dart';
import 'package:finance_app/ui/screens/planner/planner_screen.dart';
import 'package:finance_app/ui/screens/reports/reports_screen.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/screens/transactions/transactions_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

const _long = 'Synthetic household item with an unusually long label';
const _bank = LedgerAccount(
  id: 'layout-account',
  name: _long,
  kind: AccountKind.asset,
  ownerId: 'me',
  openingPaise: 98765432125,
);
final _record = LedgerTransaction(
  id: 'layout-record',
  workspaceId: 'me',
  title: _long,
  date: DateTime.now(),
  kind: TransactionKind.expense,
  category: 'Long synthetic category',
  accountLabel: _long,
  status: RecordStatus.needsReview,
  postings: const [
    Posting('layout-account', -76543210987),
    Posting('expense', 76543210987),
  ],
);

AppController _fixture() {
  final app = AppController(repo: DemoRepository());
  app.addAccount(_bank);
  app.addTransaction(_record);
  app.saveBudget(
    const Budget(
      id: 'layout-budget',
      workspaceId: 'me',
      title: _long,
      limitPaise: 98765432125,
    ),
  );
  app.addDebt(
    Debt(
      id: 'layout-debt',
      workspaceId: 'me',
      kind: DebtKind.lent,
      person: _long,
      amountPaise: 98765432125,
      date: DateTime.now(),
      note: _long,
    ),
  );
  app.addGoal(
    const Goal(
      id: 'layout-goal',
      workspaceId: 'me',
      title: _long,
      savedPaise: 76543210987,
      targetPaise: 98765432125,
      detail: _long,
    ),
  );
  for (final type in PlanType.values) {
    app.saveItem(
      PlannerItem(
        id: 'layout-${type.name}',
        workspace: 'me',
        type: type,
        title: _long,
        amount: 76543210987,
        note: _long,
        date: DateTime.now(),
        interval: 1,
        basis: 98765432125,
        account: _bank.id,
      ),
    );
  }
  app.createGoldLoan(
    GoldLoan(
      id: 'layout-gold',
      borrower: _long,
      lender: _long,
      pieces: const [(name: _long, mg: 14500)],
      opening: 987654321,
      unpaid: 1234567,
      terms: [
        PledgeTerms(
          DateTime.now().subtract(const Duration(days: 10)),
          1200,
          DateTime.now().add(const Duration(days: 20)),
          DateTime.now().add(const Duration(days: 20)),
        ),
      ],
    ),
  );
  return app;
}

final _surfaces = <String, Widget Function()>{
  'Home full scroll': () => HomeScreen(onTab: (_) {}, onAdd: () {}),
  'Activity with long amount': () => const TransactionsScreen(),
  'Accounts': () => const AccountsScreen(),
  'Add account': () => const AddAccountScreen(),
  'Goals': () => const GoalsScreen(),
  'Add goal': () => const AddGoalScreen(),
  'Budgets': () => const BudgetsScreen(),
  'Month plan': () => const MonthPlanScreen(),
  'Next month plan': () => MonthPlanScreen(
    month: DateTime(DateTime.now().year, DateTime.now().month + 1),
  ),
  'Budget editor': () => const BudgetEditor(),
  'Reports': () => const ReportsScreen(),
  'Debts': () => const DebtsScreen(),
  'Gold loans': () => const GoldLoansScreen(),
  'Gold pledge': () => const GoldPledgeScreen('layout-gold'),
  'More': () => const MoreScreen(),
  'Plan hub': () => const PlanHub(),
  'Data and privacy': () => const DataControls(),
  'Together signed out': () => const TogetherTab(),
  'Together inviting': () => OnlineCoupleScreen(
    repository: _LayoutTogetherRepo(
      TogetherOverview(
        memberId: 'me',
        inviteCode: 'KQ7M2P',
        inviteExpiresAt: DateTime.now().add(const Duration(minutes: 9)),
      ),
    ),
  ),
  'Together linked': () => OnlineCoupleScreen(
    repository: _LayoutTogetherRepo(
      TogetherOverview(
        memberId: 'me',
        workspaceId: 'ws-1',
        partnerId: 'partner',
        partnerName: _long,
        linkedAt: DateTime.now(),
        expenses: [
          SharedExpense(
            title: _long,
            date: DateTime.now(),
            amountPaise: 98765432125,
            ownerId: 'me',
            payerId: 'me',
            ownerShareBps: 5000,
          ),
        ],
        summaries: const [
          (
            ownerId: 'me',
            month: '2026-12-01',
            incomePaise: 98765432125,
            expensePaise: 76543210987,
          ),
        ],
        budgets: const [
          (id: 'layout-budget', title: _long, limitPaise: 98765432125),
        ],
        goals: const [
          (
            id: 'layout-goal',
            ownerId: 'me',
            title: _long,
            savedPaise: 76543210987,
            targetPaise: 98765432125,
          ),
        ],
      ),
    ),
  ),
  'Record editor': () => EntryFormScreen.saved(_record),
  for (final type in PlanType.values)
    'Planner ${type.name}': () => PlannerScreen(type),
  for (final type in PlanType.values)
    'Editor ${type.name}': () => PlanEditor(type),
};

class _LayoutTogetherRepo implements TogetherRepository {
  _LayoutTogetherRepo(this._overview);
  final TogetherOverview _overview;

  @override
  TogetherOverview? get cached => _overview;

  @override
  Future<TogetherOverview> refresh() async => _overview;

  @override
  Future<void> createInvite() async {}

  @override
  Future<void> cancelInvite(String code) async {}

  @override
  Future<bool> join(String code) async => false;

  @override
  Future<void> leave() async {}

  @override
  Future<void> recordExpense(
    TogetherOverview overview, {
    required String title,
    required int amountPaise,
    required bool paidByMe,
    required int shareBps,
  }) async {}

  @override
  Future<void> settle(int expectedPaise, int amountPaise) async {}

  @override
  Future<void> publishTotals(
    String workspaceId,
    SharedMonthlyTotals totals, {
    required bool replace,
  }) async {}

  @override
  Future<void> removeTotals(String workspaceId, String month) async {}

  @override
  Future<void> addBudget(
    String workspaceId,
    String title,
    int limitPaise,
  ) async {}

  @override
  Future<void> addGoal(
    String workspaceId,
    String title,
    int targetPaise,
  ) async {}

  @override
  Future<void> updateBudget(String id, String title, int limitPaise) async {}

  @override
  Future<void> removeBudget(String id) async {}

  @override
  Future<void> updateGoal(String id, String title, int targetPaise) async {}

  @override
  Future<void> removeGoal(String id) async {}

  @override
  Future<void> contribute(String goalId, int amountPaise) async {}
}

class _Launcher extends StatelessWidget {
  const _Launcher(this.label, this.action);
  final String label;
  final Future<void> Function(BuildContext) action;

  @override
  Widget build(BuildContext context) => Scaffold(
    body: Center(
      child: FilledButton(onPressed: () => action(context), child: Text(label)),
    ),
  );
}

Finder get _vertical => find.byWidgetPredicate(
  (widget) =>
      widget is Scrollable && widget.axisDirection == AxisDirection.down,
);

Future<void> _mount(
  WidgetTester tester,
  Widget child,
  Size size,
  double scale,
) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  tester.platformDispatcher.textScaleFactorTestValue = scale;
  addTearDown(tester.view.reset);
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  final app = _fixture();
  addTearDown(app.dispose);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        deviceServicesProvider.overrideWithValue(
          const PlatformDeviceServices(),
        ),
      ],
      child: BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: child),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _scroll(WidgetTester tester) async {
  for (var i = 0; i < 18; i++) {
    final scroller = _vertical.hitTestable().evaluate();
    if (scroller.isEmpty) return;
    final f = _vertical.hitTestable().first;
    final position = tester.state<ScrollableState>(f).position;
    if (position.extentAfter < 1) return;
    await tester.drag(f, const Offset(0, -305));
    await tester.pumpAndSettle();
  }
}

Future<void> _tapVisible(WidgetTester tester, Finder finder) async {
  for (var i = 0; i < 18 && finder.hitTestable().evaluate().isEmpty; i++) {
    await tester.drag(_vertical.hitTestable().last, const Offset(0, -145));
    await tester.pumpAndSettle();
  }
  expect(finder.hitTestable(), findsWidgets);
  await tester.tap(finder.hitTestable().first);
  await tester.pumpAndSettle();
}

void main() {
  for (final size in [const Size(320, 640), const Size(390, 844)]) {
    final scale = size.width == 320 ? 2.0 : 1.0;
    final name = '${size.width.toInt()}px/${(scale * 100).toInt()}%';
    for (final surface in _surfaces.entries) {
      testWidgets('$name ${surface.key}', (tester) async {
        await _mount(tester, Scaffold(body: surface.value()), size, scale);
        await _scroll(tester);
      });
    }

    testWidgets(
      '$name report expansion keeps long money and category readable',
      (tester) async {
        await _mount(
          tester,
          const ReportsScreen(tab: StatTab.report),
          size,
          scale,
        );
        // The month table sits below the charts, a long way down at 200%.
        final month = find.descendant(
          of: find.byType(ExpansionTile),
          matching: find.text(monthYear(_record.date)),
        );
        await tester.scrollUntilVisible(
          month,
          300,
          scrollable: _vertical.first,
        );
        await tester.pumpAndSettle();
        await _tapVisible(tester, month);
        await _tapVisible(
          tester,
          find.descendant(
            of: find.byType(ExpansionTile),
            matching: find.text(_record.category),
          ),
        );
        expect(
          find.text(money(_record.amountPaise, showPaise: true)),
          findsWidgets,
        );
        ProviderScope.containerOf(
          tester.element(find.byType(ReportsScreen)),
          listen: false,
        ).read(bookControllerProvider).toggleBalance();
        await tester.pumpAndSettle();
        expect(
          find.text(money(_record.amountPaise, showPaise: true)),
          findsNothing,
        );
        expect(find.text('₹ ••••'), findsWidgets);
      },
    );

    testWidgets('$name debt form scrolls with keyboard and large text', (
      tester,
    ) async {
      await _mount(tester, const DebtsScreen(), size, scale);
      await tester.tap(find.byTooltip('Add a debt'));
      await tester.pumpAndSettle();
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        const MethodChannel('flutter_contacts'),
        (call) async => call.method == 'permissions.request' ? 'granted' : null,
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('flutter_contacts'),
          null,
        ),
      );
      await _tapVisible(tester, find.text('No, skip'));
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 246);
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text('Choose date'));
      await tester.pumpAndSettle();
      expect(find.byType(DatePickerDialog), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.byTooltip('Close'));
      expect(find.byType(DebtFormPage), findsNothing);
    });

    testWidgets('$name transaction details and refund entry', (tester) async {
      await _mount(
        tester,
        _Launcher('Open record', (c) => showTransactionDetails(c, _record)),
        size,
        scale,
      );
      await tester.tap(find.text('Open record'));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text('Record refund'));
      tester.view.viewInsets = const FakeViewPadding(bottom: 250);
      await tester.pumpAndSettle();
      expect(find.text('Record').hitTestable(), findsOneWidget);
      await _tapVisible(tester, find.text('Cancel'));
    });

    testWidgets('$name category sheet closes without errors', (tester) async {
      await _mount(
        tester,
        const _Launcher('Add record', showAddSheet),
        size,
        scale,
      );
      await tester.tap(find.text('Add record'));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text('Expense'));
      await tester.pumpAndSettle();
      await _tapVisible(tester, find.text('Category'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).last, 'Groceries');
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('Groceries'), findsOneWidget);
    });

    testWidgets('$name transfer form and keyboard', (tester) async {
      await _mount(
        tester,
        const _Launcher('Add record', showAddSheet),
        size,
        scale,
      );
      await tester.tap(find.text('Add record'));
      await tester.pumpAndSettle();
      final transfer = find.text('Transfer').hitTestable();
      if (transfer.evaluate().isEmpty) {
        await tester.scrollUntilVisible(
          find.text('Transfer'),
          120,
          scrollable: _vertical.last,
        );
      }
      await tester.tap(transfer);
      await tester.pumpAndSettle();
      tester.view.viewInsets = const FakeViewPadding(bottom: 260);
      await tester.pumpAndSettle();
      await _scroll(tester);
      expect(find.byTooltip('Save record').hitTestable(), findsOneWidget);
    });
  }
}
