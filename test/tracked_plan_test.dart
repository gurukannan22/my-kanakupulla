import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/bank_logo_cache.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/tracked_plan.dart';
import 'package:finance_app/domain/tracked_services.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/screens/trackers/tracker_form.dart';
import 'package:finance_app/ui/screens/trackers/trackers_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bank_logo_test.dart' show MemoryStore;

final today = DateUtils.dateOnly(DateTime.now());
DateTime ago(int days) => DateTime(today.year, today.month, today.day - days);

PlannerItem plan({
  String id = 'p1',
  String title = 'Netflix',
  int amount = 19900,
  DateTime? date,
  int interval = 1,
  bool done = false,
  String account = 'bank',
  PlannedPayment payment = const PlannedPayment(preset: PaymentPreset.ott),
}) => PlannerItem(
  id: id,
  workspace: 'me',
  type: PlanType.bill,
  title: title,
  amount: amount,
  date: date ?? today,
  note: 'Subscriptions',
  account: account,
  interval: interval,
  anchorDay: (date ?? today).day,
  done: done,
  payment: payment,
);

AppController book() {
  final app = decodeBook(null, 'Fixture');
  addTearDown(app.dispose);
  app.addAccount(
    const LedgerAccount(
      id: 'bank',
      name: 'Bank',
      kind: AccountKind.asset,
      ownerId: 'me',
    ),
  );
  return app;
}

Future<void> tap(WidgetTester tester, Finder target) async {
  await tester.ensureVisible(target);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await tester.pumpAndSettle();
}

Widget host(AppController app, Widget home) => ProviderScope(
  overrides: [
    bankLogoSourceProvider.overrideWithValue(
      BankLogoCache.test(MemoryStore(), (_) async => null),
    ),
  ],
  child: BookScope(
    controller: app,
    child: MaterialApp(theme: buildTheme(), home: home),
  ),
);

void main() {
  setUpAll(() => kUseGoogleFonts = false);

  group('stock', () {
    final stock = SupplyStock(
      left: 10000,
      perDay: 1000,
      pack: 30000,
      countedOn: DateTime(2027, 1, 1),
      unit: 'tablets',
    );

    test('counts down by the daily use and asks to reorder early', () {
      expect(stock.leftOn(DateTime(2027, 1, 4)), 7000);
      expect(stock.daysLeftOn(DateTime(2027, 1, 4)), 7);
      expect(stock.leftOn(DateTime(2027, 3, 1)), 0);
      expect(stock.reorderOn.isBefore(stock.finishesOn), isTrue);
    });

    test('a refill adds to what is left', () {
      final next = stock.refilled(DateTime(2027, 1, 6));
      expect(next.leftOn(DateTime(2027, 1, 6)), 35000);
      expect(next.refills, 1);
    });

    test('half tablets survive saving', () {
      expect(parseQuantity('0.5'), 500);
      expect(quantityText(500), '0.5');
      expect(parseQuantity('abc'), isNull);
      expect(SupplyStock.fromJson(stock.toJson())?.unit, 'tablets');
    });
  });

  test('tracker fields survive saving and loading', () {
    final item = plan(
      payment: const PlannedPayment(
        preset: PaymentPreset.ott,
        autoPay: true,
        remindDays: 3,
        dateUnknown: true,
      ),
    );
    final loaded = PlannerItem.fromJson(item.toJson());
    expect(loaded.payment.autoPay, isTrue);
    expect(loaded.payment.remindDays, 3);
    expect(loaded.payment.dateUnknown, isTrue);
  });

  test('totals turn every cadence into a year', () {
    final totals = trackerTotals([
      plan(amount: 10000),
      plan(id: 'p2', amount: 149900, interval: 12),
      plan(id: 'p3', amount: 5000, done: true),
    ]);
    expect(totals.yearly, 269900);
    expect(totals.count, 2);
  });

  test('status follows the date', () {
    expect(plan(date: ago(1)).trackerStatus(today), TrackerStatus.overdue);
    expect(plan(date: ago(-2)).trackerStatus(today), TrackerStatus.soon);
    expect(plan(date: ago(-60)).trackerStatus(today), TrackerStatus.active);
    expect(
      plan(
        done: true,
        payment: const PlannedPayment(
          preset: PaymentPreset.ott,
          dateUnknown: true,
        ),
      ).trackerStatus(today),
      TrackerStatus.dateNeeded,
    );
    expect(plan(done: true).trackerStatus(today), TrackerStatus.stopped);
  });

  test('reminder text never names the medicine', () {
    final item = plan(
      title: 'Metformin',
      payment: const PlannedPayment(preset: PaymentPreset.medicine),
    );
    expect(reminderText(item), isNot(contains('Metformin')));
  });

  test('regular payments are found, and tracked ones are left out', () {
    final app = book();
    for (final days in [62, 31, 1]) {
      app.addTransaction(
        LedgerTransaction(
          id: 'cloud-$days',
          workspaceId: 'me',
          title: 'Cloud backup',
          category: 'Subscriptions',
          date: ago(days),
          kind: TransactionKind.expense,
          postings: const [Posting('bank', -13000), Posting('expense', 13000)],
        ),
      );
    }
    final found = findRegularPayments(
      app.transactions,
      tracked: const [],
      today: today,
    );
    expect(found.single.title, 'Cloud backup');
    expect(found.single.interval, 1);
    expect(
      findRegularPayments(
        app.transactions,
        tracked: [plan(title: 'Cloud backup')],
        today: today,
      ),
      isEmpty,
    );
  });

  test('paying a refill records one expense and restocks', () {
    final app = book();
    app.saveItem(
      plan(
        title: 'Vitamin D',
        interval: 0,
        payment: PlannedPayment(
          preset: PaymentPreset.medicine,
          stock: SupplyStock(
            left: 2000,
            perDay: 1000,
            pack: 30000,
            countedOn: today,
          ),
        ),
      ),
    );
    final before = app.transactions.length;
    expect(
      app.recordPlan(app.items.single, paidOn: today, recordSeparately: true),
      isTrue,
    );
    expect(app.transactions.length, before + 1);
    expect(app.items.single.done, isFalse);
    expect(app.items.single.payment.stock!.leftOn(today), 32000);
    expect(app.paymentsForPlan(app.items.single), hasLength(1));
  });

  test('skipping moves the date without a record', () {
    final app = book();
    app.saveItem(plan());
    final before = app.transactions.length;
    expect(app.advancePlan(app.items.single), isTrue);
    expect(app.transactions.length, before);
    expect(app.items.single.date!.isAfter(today), isTrue);
  });

  test('services are found by name or everyday word', () {
    expect(trackedServices.where((s) => s.matches('claude')), isNotEmpty);
    expect(trackedServices.where((s) => s.matches('prime')), isNotEmpty);
    expect(
      trackedServices.where((s) => s.matches('')),
      hasLength(trackedServices.length),
    );
  });

  testWidgets('a subscription can be added without knowing its date', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = book();
    await tester.pumpWidget(host(app, const TrackersScreen()));
    await tap(tester, find.byTooltip('Track something'));
    await tester.enterText(find.byType(TextField).first, 'Netflix');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Netflix').hitTestable().first);
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '199');
    await tap(tester, find.text('Save'));
    expect(app.items.single.payment.dateUnknown, isTrue);
    expect(app.items.single.payment.service, 'netflix');
    expect(find.text('Needs attention'), findsOneWidget);
    expect(find.text('Add the renewal date'), findsOneWidget);

    await tap(tester, find.text('Netflix'));
    expect(find.text('Add the date'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('marking as paid records it and shows the next date', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 780);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final app = book();
    app.saveItem(plan());
    final before = app.transactions.length;
    await tester.pumpWidget(host(app, const TrackersScreen()));
    await tap(tester, find.text('Netflix').last);
    await tap(tester, find.text('Mark as paid'));
    await tap(tester, find.text('Save payment'));
    expect(app.transactions.length, before + 1);
    expect(find.textContaining('Payment saved. Next'), findsOneWidget);
    expect(find.text('Payments'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('coming payments repeat, count overdue once and leave out refills '
      'bought', () {
    final day = DateTime(2027, 1, 10);
    final coming = comingPayments([
      plan(date: DateTime(2027, 1, 20)),
      plan(id: 'late', title: 'Late', date: DateTime(2026, 11, 5)),
      plan(
        id: 'weekly',
        title: 'Water',
        date: DateTime(2027, 1, 12),
        interval: 0,
        payment: const PlannedPayment(preset: PaymentPreset.ott, everyDays: 14),
      ),
      plan(id: 'stopped', done: true, date: day),
      plan(id: 'free', amount: 0, date: day),
      plan(id: 'far', date: DateTime(2027, 2, 9)),
    ], today: day);
    expect(coming.map((c) => (c.item.id, c.date)), [
      ('late', day),
      ('weekly', DateTime(2027, 1, 12)),
      ('p1', DateTime(2027, 1, 20)),
      ('weekly', DateTime(2027, 1, 26)),
      ('late', DateTime(2027, 2, 5)),
    ]);
  });

  test('logo links are https websites or images only', () {
    expect(parseLogoLink(' Example.com '), 'https://example.com');
    expect(
      parseLogoLink('http://example.com/a.png#x'),
      'https://example.com/a.png',
    );
    for (final bad in [
      '',
      'milk',
      'ftp://example.com',
      'https://me:pw@example.com',
      'https://example.com:8080',
      'http://127.0.0.1/a.png',
      'javascript:alert(1)',
      'https://example.com/${'a' * 200}',
    ]) {
      expect(parseLogoLink(bad), isNull, reason: bad);
    }
  });

  test('names find their brand without guessing', () {
    expect(serviceForTitle('Netflix')?.key, 'netflix');
    expect(serviceForTitle('My tablets'), isNull);
    for (final s in trackedServices.where((s) => s.isBrand)) {
      expect(BankLogoCache.urlFor('service:${s.key}'), startsWith('https://'));
    }
    final keys = [for (final s in trackedServices) s.key];
    expect(keys.toSet().length, keys.length);
  });

  test('one missing brand logo asks for all, so none stands out', () async {
    final asked = <String>[];
    final cache = BankLogoCache.test(MemoryStore(), (slug) async {
      asked.add(slug);
      return null;
    });
    await cache.load('service:netflix');
    await pumpEventQueue(times: 400);
    final brands = trackedServices.where((s) => s.isBrand);
    expect(asked.toSet(), {for (final s in brands) 'service:${s.key}'});
    expect(asked.length, brands.length);

    asked.clear();
    await cache.load('link:https://example.com');
    expect(asked, ['link:https://example.com']);
  });

  testWidgets('every kind has a tile that filters or adds the first', (
    tester,
  ) async {
    phone(tester);
    final app = book()
      ..saveItem(plan())
      ..saveItem(medicine());
    await tester.pumpWidget(host(app, const TrackersScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('1 · ₹'), findsNWidgets(2));
    expect(find.text('Add the first'), findsNWidgets(2));

    await tap(tester, find.text('Refills'));
    expect(find.text('Netflix'), findsNothing);
    expect(find.text('Tablets'), findsWidgets);
    await tap(tester, find.text('Refills'));
    expect(find.text('Netflix'), findsWidgets);

    await tap(tester, find.text('Recharges'));
    expect(find.text('What do you want to track?'), findsOneWidget);
    expect(find.text('Recharges and internet'), findsOneWidget);
    expect(find.text('Medicines and supplies'), findsNothing);
  });

  testWidgets('hidden balances hide every amount', (tester) async {
    phone(tester);
    final app = book()..saveItem(plan());
    if (app.showBalance) app.toggleBalance();
    await tester.pumpWidget(host(app, const TrackersScreen()));
    await tester.pumpAndSettle();
    expect(find.textContaining('199'), findsNothing);
    await tap(tester, find.text('Netflix').last);
    expect(find.textContaining('199'), findsNothing);
  });

  testWidgets('editing keeps the brand, and a link is saved', (tester) async {
    phone(tester);
    final app = book()
      ..saveItem(
        plan(
          title: 'Family plan',
          payment: const PlannedPayment(
            preset: PaymentPreset.ott,
            service: 'netflix',
          ),
        ),
      );
    await tester.pumpWidget(host(app, TrackerForm(existing: app.items.single)));
    final link = find.widgetWithText(TextFormField, 'Website or logo link');
    await tester.ensureVisible(link);
    await tester.enterText(link, 'nonsense');
    await tap(tester, find.text('Save'));
    expect(find.text('Enter a website such as example.com.'), findsOneWidget);
    await tester.enterText(link, 'example.com');
    await tap(tester, find.text('Save'));
    expect(app.items.single.payment.service, 'netflix');
    expect(app.items.single.payment.logoUrl, 'https://example.com');
  });

  testWidgets('screens fit a small phone with large text', (tester) async {
    phone(tester);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    final app = book();
    await tester.pumpWidget(host(app, const TrackersScreen()));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    app
      ..saveItem(plan(title: 'A very long subscription name for testing'))
      ..saveItem(medicine());
    await tester.pumpAndSettle();
    Future<void> scrollTo(Finder target) async {
      for (var i = 0; i < 12 && target.evaluate().isEmpty; i++) {
        await tester.drag(find.byType(ListView).last, const Offset(0, -300));
        await tester.pumpAndSettle();
      }
      expect(tester.takeException(), isNull);
    }

    final row = find.textContaining('used each day');
    await scrollTo(row);
    await tap(tester, row);
    await scrollTo(find.text('Correct the count'));
    expect(find.text('Correct the count'), findsOneWidget);
    await tap(tester, find.byTooltip('Delete'));
    expect(find.text('Delete Tablets?'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

void phone(WidgetTester tester) {
  tester.view.physicalSize = const Size(360, 780);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

PlannerItem medicine() => plan(
  id: 'm1',
  title: 'Tablets',
  amount: 24000,
  interval: 0,
  date: DateTime(today.year, today.month, today.day + 12),
  payment: PlannedPayment(
    preset: PaymentPreset.medicine,
    remindDays: 3,
    stock: SupplyStock(
      left: 15000,
      perDay: 1000,
      pack: 30000,
      countedOn: today,
      unit: 'tablets',
    ),
  ),
);
