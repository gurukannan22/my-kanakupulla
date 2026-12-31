import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/application/dues.dart';
import 'package:finance_app/application/month_plan.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart' hide Visibility;
import 'package:finance_app/domain/month_plan.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/reminder_plan.dart';
import 'package:finance_app/domain/tracked_plan.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/budgets/budgets_screen.dart';
import 'package:finance_app/ui/screens/dues/dues_screen.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/screens/month_plan/month_plan_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

final _now = DateTime.now();
DateTime _in(int months, int day) =>
    DateTime(_now.year, _now.month + months, day, 9);
final _next = _in(1, 1);
final _nextName = monthName(_next.month);

final _down = find.byWidgetPredicate(
  (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
);

class _Device implements DeviceServices {
  _Device({this.allowed = true});
  final bool allowed;
  final asked = <PlannerItem>[];

  @override
  Future<bool> scheduleReminder(PlannerItem item) async {
    asked.add(item);
    return allowed;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

AppController _book({bool empty = false}) {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  if (empty) return app;
  app.addAccount(
    const LedgerAccount(
      id: 'bank',
      name: 'HDFC Bank',
      kind: AccountKind.asset,
      ownerId: 'me',
      openingPaise: 9000000,
    ),
  );
  for (var back = 1; back <= 3; back++) {
    app.addTransaction(
      LedgerTransaction(
        id: 'pay-$back',
        workspaceId: 'me',
        title: 'Pay',
        category: 'Salary',
        date: _in(-back, 2),
        kind: TransactionKind.income,
        postings: const [Posting('income', -6200000), Posting('bank', 6200000)],
      ),
    );
  }
  app.saveItem(
    PlannerItem(
      id: 'rent',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Rent',
      amount: 1200000,
      date: _in(1, 5),
      account: 'bank',
      note: 'Rent',
      interval: 1,
    ),
  );
  return app;
}

Future<void> _show(
  WidgetTester tester,
  AppController app,
  Widget page, {
  double text = 1,
  bool dark = false,
  _Device? device,
  Size size = const Size(390, 844),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final theme = buildTheme(dark ? Brightness.dark : Brightness.light);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        if (device != null) deviceServicesProvider.overrideWithValue(device),
      ],
      child: BookScope(
        controller: app,
        child: MediaQuery(
          data: MediaQueryData(size: size, textScaler: TextScaler.linear(text)),
          child: MaterialApp(
            theme: theme,
            home: Scaffold(body: page),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => kUseGoogleFonts = false);
  tearDown(() => buildTheme(Brightness.light));

  testWidgets('Budgets opens the plan and any month can be planned', (
    tester,
  ) async {
    await _show(tester, _book(), const BudgetsScreen());
    expect(find.text('Plan this month'), findsOneWidget);
    await tester.tap(find.text('Open'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    expect(find.text('Plan $_nextName'), findsOneWidget);
    expect(find.text('₹62,000 in, ₹12,000 planned'), findsOneWidget);
    expect(find.text('Rent'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Previous month'));
    await tester.pumpAndSettle();
    expect(
      find.text('How ${monthName(_in(-1, 1).month)} went'),
      findsOneWidget,
    );
    expect(find.text('Try a change'), findsNothing);
  });

  testWidgets('trying a change keeps nothing until it is used', (tester) async {
    final app = _book();
    await _show(tester, app, MonthPlanScreen(month: _next));
    await tester.tap(find.text('Try a change'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Rent').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ ₹5,000'));
    await tester.pumpAndSettle();
    expect(find.text('was ₹50,000'), findsOneWidget);
    expect(find.text('₹45,000'), findsWidgets);
    await tester.tap(find.text('Discard'));
    await tester.pumpAndSettle();
    expect(app.monthPlans.isEmpty, isTrue);

    await tester.tap(find.text('Rent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('+ ₹1,000'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Use in my plan'));
    await tester.pumpAndSettle();
    expect(find.text('₹62,000 in, ₹13,000 planned'), findsOneWidget);
    expect(app.transactions, hasLength(3));
    expect(app.items.single.amount, 1200000);
    await tester.tap(find.text('Rent'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Go back to ₹12,000'));
    await tester.pumpAndSettle();
    expect(app.monthPlans.isEmpty, isTrue);
  });

  testWidgets('expected money can be added, changed and removed', (
    tester,
  ) async {
    final app = _book();
    await _show(tester, app, MonthPlanScreen(month: _next));
    await tester.tap(find.text('Add to plan'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Money coming in'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('Enter a name'), findsOneWidget);
    await tester.enterText(find.byType(TextFormField).first, 'Freelance');
    await tester.enterText(find.byType(TextFormField).last, '6000');
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();
    expect(find.text('₹68,000 in, ₹12,000 planned'), findsOneWidget);
    // Only that month has it.
    expect(app.monthPlan(_in(2, 1))!.totals.moneyIn, 6200000);
    await tester.tap(find.text('Freelance'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Remove from plan'));
    await tester.pumpAndSettle();
    expect(find.text('₹62,000 in, ₹12,000 planned'), findsOneWidget);
    await tester.tap(find.text('Undo'));
    await tester.pumpAndSettle();
    expect(app.monthPlans.income, hasLength(1));
  });

  testWidgets('Home keeps asking until Finish plan is tapped', (tester) async {
    final app = _book();
    // On from last month, so the plan for a month is waiting today.
    app.saveMonthPlans(const MonthPlans().withReminder(1, _in(-2, 1)));
    final month = app.monthPlans.waiting(_now)!;
    final title = 'Plan ${monthName(month.month)}';
    await _show(tester, app, HomeScreen(onTab: (_) {}, onAdd: () {}));
    await tester.scrollUntilVisible(
      find.text(title),
      200,
      scrollable: _down.first,
    );
    // Nothing on it closes it.
    expect(
      find.descendant(
        of: find.ancestor(of: find.text(title), matching: find.byType(Row)),
        matching: find.byIcon(Icons.close_rounded),
      ),
      findsNothing,
    );
    await tester.tap(find.text(title));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(
      find.text('Finish plan'),
      200,
      scrollable: _down.last,
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('Finish plan'));
    await tester.pumpAndSettle();
    expect(find.text('Plan finished'), findsOneWidget);
    expect(app.monthPlans.waiting(_now), isNull);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text(title), findsNothing);
  });

  testWidgets('the reminder is set for the chosen day', (tester) async {
    final app = _book(), device = _Device();
    await _show(tester, app, const PlanReminderScreen(), device: device);
    expect(find.text('Day of the month'), findsNothing);
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(app.monthPlans.remindDay, 25);
    await tester.tap(find.byKey(const ValueKey('billing-day-3')));
    await tester.pumpAndSettle();
    expect(find.text('The 3rd, at about 9 am'), findsOneWidget);
    expect(app.monthPlans.remindDay, 3);
    expect(device.asked, isNotEmpty);
    expect(device.asked.last.date!.day, 3);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(app.monthPlans.isEmpty, isTrue);
  });

  testWidgets('blocked notifications are explained', (tester) async {
    await _show(
      tester,
      _book(),
      const PlanReminderScreen(),
      device: _Device(allowed: false),
    );
    await tester.tap(find.byType(Switch));
    await tester.pumpAndSettle();
    expect(find.textContaining('Notifications are off'), findsOneWidget);
  });

  testWidgets('a tapped notification opens the month it is about', (
    tester,
  ) async {
    final app = _book();
    late BuildContext page;
    await _show(
      tester,
      app,
      Builder(
        builder: (context) {
          page = context;
          return const SizedBox();
        },
      ),
    );
    app.saveMonthPlans(const MonthPlans().withReminder(1, _in(-2, 1)));
    final item = app
        .reminderItems(_now)
        .firstWhere((i) => i.id.startsWith(monthPlanReminderPrefix));
    openReminder(page, app, (id: item.id, on: item.date!, pay: false)).ignore();
    await tester.pumpAndSettle();
    final month = app.monthPlans.waiting(item.date!)!;
    expect(find.text('Plan ${monthName(month.month)}'), findsOneWidget);
  });

  test('one notification a day, with no amount or Paid button', () {
    final app = _book();
    final now = DateTime(2027, 1, 24, 12);
    app.saveMonthPlans(
      const MonthPlans().withReminder(25, DateTime(2027, 1, 2)),
    );
    List<PlannedReminder> coming() => [
      for (final r in planReminders(app.reminderItems(now), now))
        if (r.item.id.startsWith(monthPlanReminderPrefix)) r,
    ];
    final days = coming();
    expect(days.take(3).map((r) => r.day.day), [25, 26, 27]);
    expect(days.map((r) => r.day).toSet(), hasLength(days.length));
    expect(days.map((r) => r.item.id).toSet(), hasLength(days.length));
    expect(canRecordFromReminder(days.first.item), isFalse);
    expect(
      reminderText(days.first.item),
      'Your plan for February isn’t finished yet.',
    );
    app.saveMonthPlans(
      app.monthPlans.withFinished('2027-02', (
        moneyIn: 0,
        mustPay: 0,
        setAside: 0,
        everyday: 0,
      )),
    );
    // Finished, so the next one is about March.
    expect(coming().first.day, DateTime(2027, 2, 25));
  });

  for (final (name, text, dark, empty) in const [
    ('large text', 2.0, false, false),
    ('dark mode', 1.0, true, false),
    ('no data', 1.0, false, true),
    ('large text and no data', 2.0, true, true),
  ]) {
    testWidgets('every plan page fits with $name', (tester) async {
      final app = _book(empty: empty);
      for (final page in [
        const BudgetsScreen(),
        const MonthPlanScreen(),
        MonthPlanScreen(month: _next),
        MonthPlanScreen(month: _in(-1, 1)),
        IncomeForm(month: _next),
        const PlanReminderScreen(),
      ]) {
        await _show(
          tester,
          app,
          KeyedSubtree(key: UniqueKey(), child: page),
          text: text,
          dark: dark,
          size: const Size(360, 740),
        );
        expect(tester.takeException(), isNull, reason: '$page');
      }
      if (empty) return;
      await _show(
        tester,
        app,
        MonthPlanScreen(key: UniqueKey(), month: _next),
        text: text,
        dark: dark,
        size: const Size(360, 740),
      );
      await tester.tap(find.text('Try a change'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Rent').last);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });
  }

  testWidgets('hidden balances hide every amount', (tester) async {
    final app = _book()..toggleBalance();
    await _show(tester, app, MonthPlanScreen(month: _next));
    expect(find.textContaining(RegExp('₹[0-9]')), findsNothing);
    await tester.tap(find.text('Rent'));
    await tester.pumpAndSettle();
    expect(find.textContaining('62,000'), findsNothing);
    expect(find.textContaining('12,000'), findsNothing);
  });
}
