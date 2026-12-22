import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/bank_logo_cache.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/domain/tracked_plan.dart';
import 'package:finance_app/domain/tracked_services.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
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
    await tap(tester, find.text('Track something'));
    await tester.enterText(find.byType(TextField).first, 'Netflix');
    await tester.pumpAndSettle();
    await tap(tester, find.widgetWithText(ActionChip, 'Netflix'));
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '199');
    await tap(tester, find.text('Save'));
    expect(app.items.single.payment.dateUnknown, isTrue);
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
    await tap(tester, find.text('Netflix'));
    await tap(tester, find.text('Mark as paid'));
    await tap(tester, find.text('Save payment'));
    expect(app.transactions.length, before + 1);
    expect(find.textContaining('Payment saved. Next'), findsOneWidget);
    expect(find.text('Payments'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
