import 'dart:io';
import 'dart:ui' as ui;

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/gold_prices.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/oropocket_gold_prices.dart';
import 'package:finance_app/domain/goal_path.dart';
import 'package:finance_app/domain/gold_price.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/account_detail/edit_account_screen.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/screens/add_goal/add_goal_screen.dart';
import 'package:finance_app/ui/screens/goal_detail/goal_detail_screen.dart';
import 'package:finance_app/ui/screens/reports/reports_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

final _price = GoldPrice(
  buyPaise: 1293756,
  sellPaise: 1253278,
  at: DateTime(2026, 12, 31, 20, 30),
  source: 'OroPocket',
);

class _Prices implements GoldPrices {
  _Prices([this.price]);
  GoldPrice? price;
  int asked = 0;

  @override
  Future<GoldPrice> latest() async {
    asked++;
    return price ?? (throw const FormatException('offline'));
  }
}

LedgerAccount _gold(String id, String icon, {int opening = 0}) => LedgerAccount(
  id: id,
  name: id,
  kind: AccountKind.asset,
  ownerId: 'me',
  icon: icon,
  openingPaise: opening,
);

Goal _goal({
  int target = 6000000,
  int saved = 0,
  DateTime? date,
  int? gold,
  bool paused = false,
}) => Goal(
  id: 'goal',
  workspaceId: 'me',
  title: 'New laptop',
  detail: '',
  savedPaise: gold == null ? saved : 0,
  targetPaise: gold == null ? target : 0,
  targetGoldMg: gold,
  savedGoldMg: gold == null ? 0 : saved,
  targetDate: date,
  paused: paused,
);

AppController _book() {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  return app;
}

const _frame = ValueKey('frame');

Future<void> _show(
  WidgetTester tester,
  AppController app,
  Widget page, {
  GoldPrices? prices,
  double scale = 1,
  Brightness brightness = Brightness.light,
  Size size = const Size(360, 1500),
}) async {
  kUseGoogleFonts = false;
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    RepaintBoundary(
      key: _frame,
      child: BookScope(
        controller: app,
        overrides: [goldPricesProvider.overrideWithValue(prices)],
        child: MaterialApp(
          debugShowCheckedModeBanner: false,
          theme: buildTheme(brightness),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(scale)),
            child: child!,
          ),
          home: page,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// Set SHOTS to a folder to keep pictures of these pages.
Future<void> _capture(WidgetTester tester, String name) async {
  final folder = Platform.environment['SHOTS'];
  if (folder == null) return;
  await tester.runAsync(() async {
    final image = await tester
        .renderObject<RenderRepaintBoundary>(find.byKey(_frame))
        .toImage(pixelRatio: 2);
    final png = await image.toByteData(format: ui.ImageByteFormat.png);
    File('$folder/$name.png').writeAsBytesSync(png!.buffer.asUint8List());
  });
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pumpAndSettle();
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

String _field(WidgetTester tester, String label) => tester
    .widget<TextFormField>(find.widgetWithText(TextFormField, label))
    .controller!
    .text;

void main() {
  setUpAll(() async {
    if (Platform.environment['SHOTS'] == null) return;
    for (final (family, paths) in [
      ('MaterialIcons', [?Platform.environment['ICON_FONT']]),
      ('Roboto', [?Platform.environment['TEXT_FONT']]),
      (
        'HankenGrotesk',
        [
          for (final weight in [400, 500, 600, 700, 800])
            'assets/fonts/HankenGrotesk-$weight.ttf',
        ],
      ),
    ]) {
      final loader = FontLoader(family);
      for (final path in paths) {
        loader.addFont(
          Future.value(ByteData.sublistView(File(path).readAsBytesSync())),
        );
      }
      await loader.load();
    }
  });

  group('gold price', () {
    final now = DateTime.utc(2026, 12, 31, 20, 31);
    String answer({
      Object buy = 12937.56,
      Object sell = 12532.78,
      String currency = 'INR',
      String unit = 'gram',
      String at = '2026-12-31T20:30:00.258Z',
    }) =>
        '{"data":{"gold":{"buy":$buy,"sell":$sell,"currency":"$currency",'
        '"unit":"$unit"},"timestamp":"$at"}}';

    test('reads rupees for a gram as paise', () {
      final price = goldPriceFrom(answer(), now)!;
      expect((price.buyPaise, price.sellPaise), (1293756, 1253278));
    });

    test('refuses an answer that is not a sensible rupee price', () {
      for (final bad in [
        'not json',
        '{}',
        answer(currency: 'USD'),
        answer(unit: 'ounce'),
        answer(sell: 0),
        answer(sell: 13000),
        answer(buy: '"12937"'),
        answer(at: '2026-12-20T20:30:00Z'),
      ]) {
        expect(goldPriceFrom(bad, now), isNull, reason: bad);
      }
    });

    test('is read once an hour, and again after a failure', () async {
      var clock = now, reads = 0, fails = true;
      final prices = OroPocketGoldPrices(
        now: () => clock,
        read: () async {
          reads++;
          return fails ? 'down' : answer();
        },
      );
      await expectLater(prices.latest(), throwsFormatException);
      fails = false;
      await Future.wait([prices.latest(), prices.latest()]);
      await prices.latest();
      expect(reads, 2);
      clock = clock.add(const Duration(minutes: 59));
      await prices.latest();
      expect(reads, 2);
      clock = clock.add(const Duration(minutes: 2));
      await prices.latest();
      expect(reads, 3);
    });

    test('values the gold itself by weight and purity', () {
      expect(const GoldHolding(2500).worthAt(_price), 3133195);
      expect(const GoldHolding(8000, GoldPurity.k22).worthAt(_price), 9190705);
      expect(_price.costOf(1000), 1332569);
      expect(_price.weightFor(1332569), 1000);
    });
  });

  group('goal path', () {
    final today = DateTime(2026, 12, 31);

    test('spreads what is missing over the months left', () {
      final path = goalPath(
        _goal(target: 100000000, saved: 27425900, date: DateTime(2027, 12, 31)),
        today,
      )!;
      expect(path.months, 12);
      expect(path.perMonth, 6050000);
      expect(path.perMonth * path.months, greaterThanOrEqualTo(path.missing));
      expect(path.suitsDeposit, isTrue);
      expect(path.suitsFund, isFalse);
      expect(path.until, DateTime(2027, 12, 31));
    });

    test('knows when there is nothing to work out', () {
      expect(goalPath(_goal(paused: true), today), isNull);
      expect(goalPath(_goal(saved: 6000000), today), isNull);
      GoalNeed need(DateTime? date, {int planned = 0}) =>
          goalPath(_goal(date: date), today, planned: planned)!.need;
      expect(need(null), GoalNeed.date);
      expect(need(DateTime(2026, 12, 30)), GoalNeed.laterDate);
      expect(need(today), GoalNeed.now);
      expect(need(DateTime(2027, 1, 30)), GoalNeed.now);
      expect(need(DateTime(2027, 1, 31)), GoalNeed.monthly);
      expect(need(DateTime(2027, 6, 30), planned: 6000000), GoalNeed.nothing);
    });

    test('counts a gold goal in grams', () {
      final path = goalPath(
        _goal(gold: 10000, date: DateTime(2027, 12, 31)),
        today,
      )!;
      expect(path.perMonth, 840);
    });

    test('estimates deposit interest the way banks add it', () {
      // ₹5,000 a month for a year at 6%, compounded quarterly.
      expect(
        depositInterestEstimate(500000, 12),
        inInclusiveRange(195000, 200000),
      );
    });
  });

  test('weights are saved, kept private and follow the gold type', () {
    final app = _book();
    expect(
      app.addAccount(
        _gold('fund', 'gold-etf'),
        goldHolding: const GoldHolding(1000),
      ),
      isFalse,
    );
    expect(
      app.addAccount(
        _gold('ring', 'physical-gold'),
        goldHolding: const GoldHolding(8250, GoldPurity.k22),
      ),
      isTrue,
    );
    final again = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(again.dispose);
    final ring = again.accounts.firstWhere((a) => a.id == 'ring');
    expect(again.goldHolding(ring)!.weightMg, 8250);
    expect(again.goldHolding(ring)!.purity, GoldPurity.k22);
    again.editAccount(ring, 'ring', 0, icon: 'gold-etf');
    expect(again.savingsPlanning.containsKey('goldHoldings'), isFalse);
  });

  test('a new price values all weighed gold and changes no spending', () {
    final app = _book();
    app
      ..addAccount(
        _gold('coin', 'digital-gold', opening: 3000000),
        goldHolding: const GoldHolding(2500),
      )
      ..addAccount(_gold('other', 'digital-gold', opening: 700000));
    final before = summarize(app.transactions, DateTime.now());
    expect(app.updateGoldValues(_price), 1);
    final coin = app.accounts.firstWhere((a) => a.id == 'coin');
    final other = app.accounts.firstWhere((a) => a.id == 'other');
    expect(accountBalance(coin, app.transactions), 3133195);
    expect(accountBalance(other, app.transactions), 700000);
    expect(app.updateGoldValues(_price), 0);
    final after = summarize(app.transactions, DateTime.now());
    expect(
      (after.incomePaise, after.expensePaise),
      (before.incomePaise, before.expensePaise),
    );
  });

  testWidgets('a weight fills in the value until the owner types one', (
    tester,
  ) async {
    final app = _book();
    await _show(
      tester,
      app,
      const AddAccountScreen(
        initialType: 'digital-gold',
        investmentsOnly: true,
      ),
      prices: _Prices(_price),
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Weight (g)'),
      '2.5',
    );
    await tester.pumpAndSettle();
    expect(_field(tester, 'Worth now (optional)'), '31,331.95');
    expect(find.textContaining('OroPocket sell price'), findsOneWidget);
    await _capture(tester, 'add-gold');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Worth now (optional)'),
      '31000',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Weight (g)'),
      '3',
    );
    await tester.pumpAndSettle();
    expect(_field(tester, 'Worth now (optional)'), '31,000');
    await _tap(tester, find.widgetWithText(FilledButton, 'Add investment'));
    final saved = app.accounts.firstWhere((a) => a.icon == 'digital-gold');
    expect(saved.openingPaise, 3100000);
    expect(app.goldHolding(saved)!.weightMg, 3000);
  });

  testWidgets('without a price the value is typed by hand', (tester) async {
    final prices = _Prices();
    await _show(
      tester,
      _book(),
      const AddAccountScreen(
        initialType: 'physical-gold',
        investmentsOnly: true,
      ),
      prices: prices,
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Weight (g)'),
      '8',
    );
    await tester.pumpAndSettle();
    expect(_field(tester, 'Worth now (optional)'), '');
    expect(find.text('Could not get the gold price.'), findsOneWidget);
    prices.price = _price;
    await _tap(tester, find.text('Try again'));
    // 22K unless the owner says otherwise.
    expect(_field(tester, 'Worth now (optional)'), '91,907.05');
  });

  testWidgets('clearing the weight in Edit account forgets it', (tester) async {
    final app = _book()
      ..addAccount(
        _gold('coin', 'digital-gold'),
        goldHolding: const GoldHolding(2500),
      );
    final coin = app.accounts.firstWhere((a) => a.id == 'coin');
    final prices = _Prices(_price);
    await _show(tester, app, EditAccountScreen(account: coin), prices: prices);
    expect(_field(tester, 'Weight (g)'), '2.5');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Weight (g)'),
      '',
    );
    await _tap(tester, find.widgetWithText(FilledButton, 'Save'));
    expect(app.goldHolding(coin), isNull);
    expect(prices.asked, 0);
  });

  test('prices through a day keep one value and one record', () {
    final app = _book()
      ..addAccount(
        _gold('coin', 'digital-gold', opening: 3000000),
        goldHolding: const GoldHolding(2500),
      );
    final coin = app.accounts.firstWhere((a) => a.id == 'coin');
    for (final sell in [1253278, 1300000, 1200000, 1250000]) {
      final price = GoldPrice(
        buyPaise: 1350000,
        sellPaise: sell,
        at: DateTime.now(),
        source: 'OroPocket',
      );
      final worth = const GoldHolding(2500).worthAt(price);
      app.updateGoldValues(price);
      expect(accountBalance(coin, app.transactions), worth);
      // The third price is exactly what was put in, so it needs no record.
      expect(
        app.transactions.where((t) => t.isValuation).length,
        worth == 3000000 ? 0 : 1,
      );
      expect(app.items.where((i) => i.account == 'coin'), hasLength(1));
    }
  });

  test('a purchase after the weight was saved waits for a new weight', () {
    final app = _book()
      ..addAccount(
        _gold('coin', 'digital-gold', opening: 3000000),
        goldHolding: const GoldHolding(2500),
      );
    final coin = app.accounts.firstWhere((a) => a.id == 'coin');
    app
      ..updateGoldValues(_price)
      ..addTransaction(
        LedgerTransaction(
          id: 'sip',
          workspaceId: 'me',
          title: 'Gold SIP',
          date: DateTime.now(),
          kind: TransactionKind.transfer,
          category: 'Investment',
          accountLabel: 'Bank',
          status: RecordStatus.verified,
          postings: const [Posting('equity', -100000), Posting('coin', 100000)],
        ),
      );
    expect(app.goldWeightOutdated(coin), isTrue);
    expect(app.updateGoldValues(_price), 0);
    expect(accountBalance(coin, app.transactions), 3233195);
    // Editing something else is not a new weight.
    app.editAccount(
      coin,
      'coin',
      3000000,
      goldHolding: const GoldHolding(2500),
    );
    expect(app.goldWeightOutdated(coin), isTrue);
    app.editAccount(
      coin,
      'coin',
      3000000,
      goldHolding: const GoldHolding(2575),
    );
    expect(app.goldWeightOutdated(coin), isFalse);
    expect(app.updateGoldValues(_price), 1);
    expect(
      accountBalance(coin, app.transactions),
      const GoldHolding(2575).worthAt(_price),
    );
  });

  testWidgets('opening a gold holding brings its value up to date', (
    tester,
  ) async {
    final app = _book()
      ..addAccount(
        _gold('coin', 'digital-gold', opening: 3000000),
        goldHolding: const GoldHolding(2500),
      );
    await _show(
      tester,
      app,
      const AccountDetailScreen(accountId: 'coin', workspaceId: 'me'),
      prices: _Prices(_price),
    );
    final coin = app.accounts.firstWhere((a) => a.id == 'coin');
    expect(accountBalance(coin, app.transactions), 3133195);
    expect(find.textContaining('OroPocket sell price'), findsOneWidget);
  });

  testWidgets('Investments is a page of holdings with today\'s gold price', (
    tester,
  ) async {
    final app = _book()
      ..addAccount(
        _gold('Gold coins', 'digital-gold', opening: 3000000),
        goldHolding: const GoldHolding(2500),
      )
      ..addAccount(_gold('Monthly RD', 'rd', opening: 2500000))
      ..addAccount(_gold('Index fund', 'invest', opening: 4000000));
    final prices = _Prices(_price);
    await _show(tester, app, const InvestmentsScreen(), prices: prices);
    expect(find.byType(TabBar), findsNothing);
    expect(find.text('Gold'), findsOneWidget);
    expect(find.text('Deposits'), findsOneWidget);
    expect(find.textContaining('2.5 g 24K'), findsOneWidget);
    await _capture(tester, 'investments');
    // Opening the page was enough.
    expect(find.text('₹31,331.95'), findsWidgets);
    // A newer price is read by itself while the page stays open.
    prices.price = GoldPrice(
      buyPaise: 1350000,
      sellPaise: 1300000,
      at: DateTime.now(),
      source: 'OroPocket',
    );
    await tester.pump(const Duration(hours: 1));
    await tester.pumpAndSettle();
    expect(prices.asked, 2);
    expect(find.text('₹32,500'), findsWidgets);
    // With no internet the last value stays.
    prices.price = null;
    await tester.pump(const Duration(hours: 1));
    await tester.pumpAndSettle();
    expect(find.text('₹32,500'), findsWidgets);
    prices.price = _price;
    await tester.pump(const Duration(minutes: 5));
    await tester.pumpAndSettle();
    expect(find.text('₹31,331.95'), findsWidgets);
    await _tap(tester, find.text('Update value').first);
    expect(_field(tester, 'Value'), '31,331.95');
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Weight (g)'),
      '3',
    );
    await tester.pumpAndSettle();
    expect(_field(tester, 'Value'), '37,598.34');
    await _tap(tester, find.text('Save and update balance'));
    final coins = app.accounts.firstWhere((a) => a.name == 'Gold coins');
    expect(app.goldHolding(coins)!.weightMg, 3000);
    expect(accountBalance(coins, app.transactions), 3759834);
    await _tap(tester, find.text('Growth and mix'));
    expect(find.text('Statistics'), findsOneWidget);
    expect(find.byType(TabBar), findsOneWidget);
  });

  testWidgets('no price is asked for while no gold has a weight', (
    tester,
  ) async {
    final app = _book()
      ..addAccount(_gold('Index fund', 'invest', opening: 4000000))
      ..addGoal(_goal(date: DateTime(DateTime.now().year + 2)));
    final prices = _Prices(_price);
    await _show(tester, app, const InvestmentsScreen(), prices: prices);
    await _show(
      tester,
      app,
      const GoalDetailScreen(id: 'goal', workspace: 'me'),
      prices: prices,
    );
    expect(prices.asked, 0);
  });

  testWidgets('a goal suggests an RD, starts it and then is on track', (
    tester,
  ) async {
    final now = DateTime.now();
    final app = _book()
      ..addAccount(_gold('HDFC', 'bank', opening: 50000000))
      ..addGoal(_goal(date: DateTime(now.year + 1, now.month + 1, 0)));
    await _show(
      tester,
      app,
      const GoalDetailScreen(id: 'goal', workspace: 'me'),
    );
    expect(find.textContaining('Put ₹5,000 a month in an RD'), findsOneWidget);
    expect(find.textContaining('Interest could add about'), findsOneWidget);
    await _capture(tester, 'goal');
    await _tap(tester, find.text('Plan this RD'));
    await _capture(tester, 'plan-rd');
    await _tap(tester, find.widgetWithText(FilledButton, 'Add investment'));
    final rd = app.accounts.firstWhere((a) => a.icon == 'rd');
    expect(rd.openingPaise, 0);
    expect(app.accountMaturity(rd), isNotNull);
    final plan = app.investmentPayments(rd).single;
    expect((plan.amount, plan.interval), (500000, 1));
    expect(plan.payment.preset, PaymentPreset.rd);
    expect(app.goalForPlan(plan), 'goal');
    expect(
      find.text('Your planned payments reach this goal in time.'),
      findsOneWidget,
    );
    expect(app.transactions, isEmpty);
  });

  testWidgets('a gold goal suggests a weight and its cost today', (
    tester,
  ) async {
    final now = DateTime.now();
    final app = _book()
      ..addGoal(
        _goal(gold: 12000, date: DateTime(now.year + 1, now.month + 1, 0)),
      );
    await _show(
      tester,
      app,
      const GoalDetailScreen(id: 'goal', workspace: 'me'),
      prices: _Prices(_price),
    );
    expect(
      find.textContaining(
        'Buy 1 g of gold a month for 12 months, about ₹13,400',
      ),
      findsOneWidget,
    );
    expect(find.text('Plan digital gold'), findsOneWidget);
  });

  testWidgets('a new goal opens its page when it has a date', (tester) async {
    final app = _book();
    await _show(tester, app, const AddGoalScreen());
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Goal name'),
      'Trip',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Target amount'),
      '60000',
    );
    await tester.pumpAndSettle();
    expect(find.textContaining('a month'), findsNothing);
    await _tap(tester, find.text('Target date'));
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Next month'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('28'));
    await tester.pumpAndSettle();
    if (find.text('OK').evaluate().isNotEmpty) {
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
    }
    expect(find.textContaining('Set aside'), findsOneWidget);
    await _tap(tester, find.widgetWithText(FilledButton, 'Create goal'));
    expect(find.byType(GoalDetailScreen), findsOneWidget);
    expect(find.text('How to reach it'), findsOneWidget);
    expect(find.text('Goal "Trip" created.'), findsOneWidget);
  });

  testWidgets('the new pages fit 200% text in dark mode, and hide amounts', (
    tester,
  ) async {
    final app = _book()
      ..addAccount(
        _gold('Gold coins', 'physical-gold', opening: 3000000),
        goldHolding: const GoldHolding(2500, GoldPurity.k22),
      )
      ..addGoal(_goal(date: DateTime(DateTime.now().year + 8)));
    for (final page in const [
      InvestmentsScreen(),
      GoalDetailScreen(id: 'goal', workspace: 'me'),
      AddAccountScreen(initialType: 'physical-gold', investmentsOnly: true),
    ]) {
      await _show(
        tester,
        app,
        page,
        prices: _Prices(_price),
        scale: 2,
        brightness: Brightness.dark,
        size: const Size(360, 2400),
      );
      expect(tester.takeException(), isNull);
    }
    app.toggleBalance();
    await _show(
      tester,
      app,
      const InvestmentsScreen(),
      prices: _Prices(_price),
    );
    expect(find.textContaining('2.5 g'), findsNothing);
    await _show(
      tester,
      app,
      const GoalDetailScreen(id: 'goal', workspace: 'me'),
    );
    expect(find.textContaining('a month in'), findsNothing);
  });
}
