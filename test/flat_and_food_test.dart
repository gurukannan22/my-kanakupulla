import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/domain/flat_and_food.dart';
import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/list_split_engine.dart';
import 'package:finance_app/domain/statistics_period.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/home/food_home_tip.dart';
import 'package:finance_app/ui/screens/lists/split_list_screen.dart';
import 'package:finance_app/ui/screens/reports/category_records_screen.dart';
import 'package:finance_app/ui/screens/reports/reports_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Split, Visibility;
import 'package:flutter_test/flutter_test.dart';

AppController _book() {
  final repo = InMemoryLedger();
  repo.addAccount(
    const LedgerAccount(
      id: 'bank',
      name: 'Bank',
      kind: AccountKind.asset,
      ownerId: 'me',
      openingPaise: 10000000,
      icon: 'bank',
    ),
  );
  return AppController(repo: repo, profileName: 'Leo', local: true);
}

LedgerTransaction _expense(
  String id,
  int paise, {
  required String category,
  String? spentFor,
  String? refundOf,
  DateTime? date,
  Split? split,
}) => LedgerTransaction(
  id: id,
  workspaceId: 'me',
  title: id,
  date: date ?? DateTime.now(),
  kind: TransactionKind.expense,
  category: category,
  spentFor: spentFor,
  refundOf: refundOf,
  accountLabel: 'Bank',
  status: RecordStatus.verified,
  split: split,
  postings: [Posting('bank', -paise), Posting('expense', paise)],
);

Widget _wrapDark(AppController app, Widget child) => BookScope(
  controller: app,
  child: MaterialApp(
    theme: buildTheme(Brightness.dark),
    builder: (context, inner) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: const TextScaler.linear(2.0),
      ),
      child: inner!,
    ),
    home: child,
  ),
);

void main() {
  setUp(() {
    kUseGoogleFonts = false;
  });

  test('flat and food totals count only own share and lower for refunds', () {
    final now = DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    final app = _book();
    addTearDown(app.dispose);
    final power = _expense(
      'eb',
      180000,
      category: 'Electricity',
      spentFor: 'Household',
      date: day,
    );
    app
      ..addTransaction(
        _expense(
          'rent',
          1200000,
          category: 'Rent',
          spentFor: 'Me',
          date: day,
          split: const Split(paidByMe: true, mySharePaise: 600000),
        ),
      )
      ..addTransaction(power)
      ..addTransaction(
        _expense('mum-eb', 240000, category: 'Electricity', spentFor: 'Mum', date: day),
      )
      ..addTransaction(
        _expense('gas', 90000, category: 'Cooking gas', date: day),
      )
      ..addTransaction(
        _expense('groceries', 100000, category: 'Groceries', spentFor: 'Me', date: day),
      )
      ..addTransaction(
        _expense('mum-groceries', 70000, category: 'Groceries', spentFor: 'Mum', date: day),
      )
      ..addTransaction(
        _expense('delivery', 140000, category: 'Food delivery', spentFor: 'Me', date: day),
      )
      ..addTransaction(
        _expense('dining', 60000, category: 'Dining out', spentFor: 'Household', date: day),
      )
      ..addTransaction(
        _expense('pair-dining', 120000, category: 'Dining out', spentFor: 'Me + Anu', date: day),
      )
      ..addTransaction(
        LedgerTransaction(
          id: 'xfer',
          workspaceId: 'me',
          title: 'Self transfer',
          date: day,
          kind: TransactionKind.transfer,
          category: 'Rent',
          postings: const [Posting('bank', -50000), Posting('cash', 50000)],
        ),
      );
    app.refund(power, 30000);

    final summary = flatAndFoodSummary(
      cashEntries(app.transactions),
      StatPeriod(StatRange.month, now).span,
    );
    expect(summary.flatPaise, 600000 + 150000 + 90000);
    expect(summary.groceriesPaise, 100000);
    expect(summary.eatingOutPaise, 200000);
  });

  test('friend-paid unsettled shares group by month and category, clearing on repayment', () {
    final app = _book();
    addTearDown(app.dispose);
    final list = app.createSplitList(
      name: 'Flat',
      myName: 'Leo',
      initialMembers: const [(name: 'Arun', upiId: null)],
    );
    final members = app.membersForList(list.id);
    final me = members.firstWhere((m) => m.isMe);
    final arun = members.firstWhere((m) => !m.isMe);

    final e1 = app.addSplitEntry(
      listId: list.id,
      title: 'Groceries',
      date: DateTime(2026, 11, 20),
      category: 'Groceries',
      payerMemberId: arun.id,
      originalMinor: 100000,
      mode: SplitMode.equal,
      participants: members,
    )!;
    app.addSplitEntry(
      listId: list.id,
      title: 'Gas',
      date: DateTime(2026, 12, 5),
      category: 'Cooking gas',
      payerMemberId: arun.id,
      originalMinor: 60000,
      mode: SplitMode.equal,
      participants: members,
    );
    app.addSplitEntry(
      listId: list.id,
      title: 'Paid by me',
      date: DateTime(2026, 12, 6),
      category: 'Electricity',
      payerMemberId: me.id,
      originalMinor: 80000,
      mode: SplitMode.equal,
      participants: members,
    );
    // Refund against e1 lowers November groceries share.
    app.addSplitEntry(
      listId: list.id,
      title: 'Refund',
      date: DateTime(2026, 11, 22),
      category: 'Groceries',
      kind: ListEntryKind.refund,
      refundOfEntryId: e1.id,
      payerMemberId: arun.id,
      originalMinor: 20000,
      mode: SplitMode.equal,
      participants: members,
    );

    final before = friendPaidUnsettledShares(
      list: list,
      meMemberId: me.id,
      entries: app.entriesForList(list.id),
      sharesForEntry: app.sharesForEntry,
      payments: app.paymentsForList(list.id),
    );
    expect(before.map((g) => (g.month.month, g.category, g.amountPaise)), [
      (12, 'Cooking gas', 30000),
      (11, 'Groceries', 40000),
    ]);
    // Must not appear in ledger spending.
    expect(app.transactions, isEmpty);

    // Repaying ₹500 clears Nov Groceries (₹400) and ₹100 of Dec Gas.
    app.recordSplitPayment(
      listId: list.id,
      fromMemberId: me.id,
      toMemberId: arun.id,
      amountPaise: 50000,
      date: DateTime(2026, 12, 10),
    );
    final after = friendPaidUnsettledShares(
      list: list,
      meMemberId: me.id,
      entries: app.entriesForList(list.id),
      sharesForEntry: app.sharesForEntry,
      payments: app.paymentsForList(list.id),
    );
    expect(after.map((g) => (g.month.month, g.category, g.amountPaise)), [
      (12, 'Cooking gas', 20000),
    ]);
  });

  test('homeFoodTip checks eating out lead, staleness, captures, hidden and dismiss', () {
    final today = DateTime(2026, 12, 20);
    final recent = [
      _expense('g', 90000, category: 'Groceries', date: today),
      _expense('d', 180000, category: 'Food delivery', date: today),
    ];
    expect(
      homeFoodTip(
        transactions: recent,
        today: today,
        showBalance: true,
        together: false,
        waitingCaptures: 0,
        hiddenSections: const {},
      ),
      (groceriesPaise: 90000, eatingOutPaise: 180000),
    );
    expect(
      homeFoodTip(
        transactions: recent,
        today: today,
        showBalance: false,
        together: false,
        waitingCaptures: 0,
        hiddenSections: const {},
      ),
      isNull,
    );
    expect(
      homeFoodTip(
        transactions: recent,
        today: today,
        showBalance: true,
        together: true,
        waitingCaptures: 0,
        hiddenSections: const {},
      ),
      isNull,
    );
    expect(
      homeFoodTip(
        transactions: recent,
        today: today,
        showBalance: true,
        together: false,
        waitingCaptures: 1,
        hiddenSections: const {},
      ),
      isNull,
    );
    expect(
      homeFoodTip(
        transactions: recent,
        today: today,
        showBalance: true,
        together: false,
        waitingCaptures: 0,
        hiddenSections: {foodTipHiddenKey(today)},
      ),
      isNull,
    );
    // Next month reappears.
    expect(
      homeFoodTip(
        transactions: [
          _expense('g', 90000, category: 'Groceries', date: DateTime(2027, 1, 5)),
          _expense('d', 180000, category: 'Food delivery', date: DateTime(2027, 1, 5)),
        ],
        today: DateTime(2027, 1, 5),
        showBalance: true,
        together: false,
        waitingCaptures: 0,
        hiddenSections: {foodTipHiddenKey(today)},
      ),
      isNotNull,
    );
    // Stale records (>7 days old).
    expect(
      homeFoodTip(
        transactions: [
          _expense('g', 90000, category: 'Groceries', date: DateTime(2026, 12, 10)),
          _expense('d', 180000, category: 'Food delivery', date: DateTime(2026, 12, 10)),
        ],
        today: today,
        showBalance: true,
        together: false,
        waitingCaptures: 0,
        hiddenSections: const {},
      ),
      isNull,
    );
    // Too little to compare (no groceries logged).
    expect(
      homeFoodTip(
        transactions: [
          _expense('d', 180000, category: 'Food delivery', date: today),
        ],
        today: today,
        showBalance: true,
        together: false,
        waitingCaptures: 0,
        hiddenSections: const {},
      ),
      isNull,
    );
  });

  testWidgets('FoodHomeTip renders and hides for the month in dark 200%', (tester) async {
    final now = DateTime.now();
    final app = _book()
      ..addTransaction(_expense('g', 90000, category: 'Groceries', date: now))
      ..addTransaction(_expense('d', 180000, category: 'Food delivery', date: now));
    addTearDown(app.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 820);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrapDark(app, const Scaffold(body: FoodHomeTip())));
    await tester.pumpAndSettle();
    expect(
      find.text('Eating out ₹1,800 vs ₹900 groceries this month.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);

    await tester.tap(find.byTooltip('Hide tip for this month'));
    await tester.pumpAndSettle();
    expect(app.hiddenSections.contains(foodTipHiddenKey(now)), isTrue);
    expect(
      find.text('Eating out ₹1,800 vs ₹900 groceries this month.'),
      findsNothing,
    );
  });

  testWidgets('Statistics flat and food card opens records in dark 200%', (tester) async {
    final now = DateTime.now();
    final app = _book()
      ..addTransaction(
        _expense('Flat rent', 800000, category: 'Rent', date: now),
      )
      ..addTransaction(_expense('g', 90000, category: 'Groceries', date: now))
      ..addTransaction(_expense('d', 180000, category: 'Food delivery', date: now));
    addTearDown(app.dispose);
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 820);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrapDark(app, const ReportsScreen()));
    await tester.pumpAndSettle();
    await tester.ensureVisible(find.text('Living in the flat'));
    await tester.pumpAndSettle();
    expect(find.text('Groceries for home'), findsOneWidget);
    expect(find.text('Dining out & delivery'), findsOneWidget);
    await tester.tap(find.text('Living in the flat'));
    await tester.pumpAndSettle();
    expect(find.byType(CategoryRecordsScreen), findsOneWidget);
    expect(find.text('Flat rent'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('SplitListScreen shows Your recorded share in dark 200%', (tester) async {
    final app = _book();
    addTearDown(app.dispose);
    final list = app.createSplitList(
      name: 'Flat',
      myName: 'Leo',
      initialMembers: const [(name: 'Arun', upiId: null)],
    );
    final members = app.membersForList(list.id);
    final arun = members.firstWhere((m) => !m.isMe);
    app.addSplitEntry(
      listId: list.id,
      title: 'Gas',
      date: DateTime.now(),
      category: 'Cooking gas',
      payerMemberId: arun.id,
      originalMinor: 60000,
      mode: SplitMode.equal,
      participants: members,
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(360, 820);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(_wrapDark(app, SplitListScreen(listId: list.id)));
    await tester.pumpAndSettle();
    expect(find.text('Your recorded share'), findsOneWidget);
    expect(find.textContaining('Cooking gas'), findsWidgets);
    expect(tester.takeException(), isNull);
  });
}
