import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/insights.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/account_type_field.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/screens/plan_editor/plan_editor.dart';
import 'package:finance_app/ui/screens/explore/app_features.dart';
import 'package:finance_app/ui/screens/planner/plan_hub.dart';
import 'package:finance_app/ui/screens/planner/planner_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

final jan31 = DateTime(2025, 1, 31);
const advance = LedgerAccount(
  id: 'jeweller',
  name: 'Jeweller account',
  kind: AccountKind.asset,
  ownerId: 'me',
  icon: 'jewellery',
);

void main() {
  setUp(() => kUseGoogleFonts = false);

  test('payment sources exclude self and restrict deposit funding to the issuing bank', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    const card = LedgerAccount(
      id: 'visa',
      name: 'Visa',
      ownerId: 'me',
      kind: AccountKind.liability,
      icon: 'card',
    );
    const bank = LedgerAccount(
      id: 'bank',
      name: 'Savings',
      ownerId: 'me',
      kind: AccountKind.asset,
      bankDetails: BankDetails(bankName: 'HDFC Bank'),
    );
    const other = LedgerAccount(
      id: 'other',
      name: 'Other Bank',
      ownerId: 'me',
      kind: AccountKind.asset,
    );
    const rd = LedgerAccount(
      id: 'rd',
      name: 'My RD',
      ownerId: 'me',
      kind: AccountKind.asset,
      icon: 'rd',
      bankDetails: BankDetails(bankName: 'HDFC Bank'),
    );
    for (final account in [card, bank, other, rd, advance]) {
      app.addAccount(account);
    }
    PlannerItem plan(String from, LedgerAccount to, PaymentPreset preset) =>
        PlannerItem(
          id: 'p-${to.id}',
          workspace: 'me',
          type: PlanType.bill,
          title: 'Test payment',
          amount: 10000,
          date: jan31,
          account: from,
          destinationAccount: to.id,
          payment: PlannedPayment(preset: preset),
        );
    for (final from in [card.id, 'cash', other.id, rd.id]) {
      expect(
        () => app.saveItem(plan(from, rd, PaymentPreset.rd)),
        throwsStateError,
      );
    }
    expect(
      () => app.saveItem(plan(bank.id, bank, PaymentPreset.custom)),
      throwsStateError,
    );
    expect(app.items, isEmpty);
    app.saveItem(plan(bank.id, rd, PaymentPreset.rd));
    expect(app.recordPlan(app.items.single), isTrue);
    app.saveItem(plan(card.id, advance, PaymentPreset.jewellery));
    expect(app.recordPlan(app.items.last), isTrue);
    expect(accountBalance(card, app.transactions), -10000);
    expect(accountBalance(advance, app.transactions), 10000);
  });
  test(
    '28-day recurrences and finite schedules survive backup and restore',
    () {
      final book = decodeBook(null, 'Fixture');
      addTearDown(book.dispose);
      book.saveItem(
        PlannerItem(
          id: 'mobile',
          workspace: 'me',
          type: PlanType.bill,
          title: 'Mobile recharge',
          account: 'cash',
          amount: 29900,
          date: jan31,
          payment: PlannedPayment(
            preset: PaymentPreset.mobile,
            everyDays: 28,
            paymentsLeft: 3,
            endDate: DateTime(2025, 3, 1),
          ),
        ),
      );
      expect(book.recordPlan(book.items.single), isTrue);
      expect(book.items.single.date, DateTime(2025, 2, 28));
      expect(book.items.single.payment.paymentsLeft, 2);
      final restored = decodeBook(encodeBook(book), 'Fixture');
      addTearDown(restored.dispose);
      expect(restored.items.single.payment.everyDays, 28);
      expect(restored.items.single.payment.preset, PaymentPreset.mobile);
      expect(restored.recordPlan(restored.items.single), isTrue);
      expect(restored.items.single.done, isTrue);
      expect(restored.recordPlan(restored.items.single), isFalse);
    },
  );

  test('a variable bill matches the actual Activity amount once', () {
    final book = decodeBook(null, 'Fixture');
    addTearDown(book.dispose);
    final bill = PlannerItem(
      id: 'power',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Electricity',
      account: 'cash',
      date: jan31,
      interval: 1,
      anchorDay: 31,
      autoPost: true,
      payment: const PlannedPayment(
        preset: PaymentPreset.utilities,
        variableAmount: true,
      ),
    );
    book.saveItem(bill);
    book.recordDueBills(jan31);
    expect(book.transactions, isEmpty);
    final charge = LedgerTransaction(
      id: 'import-cash-electricity',
      workspaceId: 'me',
      title: 'Electricity',
      date: jan31,
      kind: TransactionKind.expense,
      status: RecordStatus.verified,
      postings: const [Posting('cash', -184500), Posting('expense', 184500)],
    );
    book.addTransaction(charge);
    expect(book.plannedTransferMatches(bill, paidAmount: 184500), [charge]);
    expect(book.recordPlan(bill, paidAmount: 184500), isFalse);
    expect(book.recordPlan(bill, paidAmount: 184500, match: charge), isTrue);
    expect(book.transactions.single.id, charge.id);
    expect(book.items.single.date, DateTime(2025, 2, 28));
    expect(book.items.single.amount, 0);
    expect(summarize(book.transactions, jan31).expensePaise, 184500);
    book.saveItem(bill);
    expect(book.recordPlan(bill, paidAmount: 184500), isTrue);
    expect(book.transactions, hasLength(1));
    expect(book.items.single.date, DateTime(2025, 2, 28));
  });

  test('jewellery contributions are advances and redemption counts the purchase once', () {
    final book = decodeBook(null, 'Fixture');
    addTearDown(book.dispose);
    book.addAccount(advance);
    final cash = book.activeAccounts.firstWhere((a) => a.id == 'cash');
    final plan = PlannerItem(
      id: 'store',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Store savings',
      account: 'cash',
      destinationAccount: advance.id,
      date: jan31,
      amount: 500000,
      interval: 1,
      payment: const PlannedPayment(
        preset: PaymentPreset.jewellery,
        paymentsLeft: 1,
      ),
    );
    book.saveItem(plan);
    expect(book.recordPlan(plan), isTrue);
    expect(book.items.single.done, isTrue);
    expect(book.items.single.payment.paymentsLeft, 0);
    expect(summarize(book.transactions, jan31).expensePaise, 0);
    final paid = LedgerTransaction(
      id: 'import-cash-topup',
      workspaceId: 'me',
      title: 'Jeweller payment',
      date: jan31,
      kind: TransactionKind.expense,
      postings: const [Posting('cash', -80000), Posting('expense', 80000)],
    );
    book.addTransaction(paid);
    expect(
      book.redeemJewelleryAdvance(advance, date: jan31, applied: 500001),
      isFalse,
    );
    expect(book.jewelleryTopUpMatches(cash, jan31, 80000), [paid]);
    expect(
      book.redeemJewelleryAdvance(
        advance,
        date: jan31,
        applied: 450000,
        topUp: 80000,
        paidFrom: cash,
      ),
      isFalse,
    );
    expect(
      book.redeemJewelleryAdvance(
        advance,
        date: jan31,
        applied: 450000,
        topUp: 80000,
        paidFrom: cash,
        match: paid,
      ),
      isTrue,
    );
    expect(book.transactions, hasLength(3));
    expect(accountBalance(advance, book.transactions), 50000);
    expect(accountBalance(cash, book.transactions), -580000);
    expect(summarize(book.transactions, jan31).expensePaise, 530000);
  });

  test('credit card EMI settles liability without counting spending twice', () {
    final book = decodeBook(null, 'Fixture');
    addTearDown(book.dispose);
    book.addAccount(
      const LedgerAccount(
        id: 'card',
        name: 'Card',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'card',
        openingPaise: -300000,
      ),
    );
    final plan = PlannerItem(
      id: 'emi',
      workspace: 'me',
      type: PlanType.bill,
      title: 'Phone EMI',
      account: 'cash',
      destinationAccount: 'card',
      date: jan31,
      amount: 100000,
      interval: 1,
      payment: const PlannedPayment(
        preset: PaymentPreset.creditCardEmi,
        paymentsLeft: 3,
      ),
    );
    book.saveItem(plan);
    expect(book.recordPlan(plan), isTrue);
    expect(book.transactions.single.kind, TransactionKind.transfer);
    expect(summarize(book.transactions, jan31).expensePaise, 0);
    expect(book.items.single.payment.paymentsLeft, 2);
  });

  testWidgets(
    'transfer pickers exclude the opposite selection and offer credit cards',
    (tester) async {
      final book = decodeBook(null, 'Fixture');
      addTearDown(book.dispose);
      for (final a in [
        const LedgerAccount(
          id: 'bank',
          name: 'Savings',
          kind: AccountKind.asset,
          ownerId: 'me',
        ),
        const LedgerAccount(
          id: 'visa',
          name: 'Visa',
          kind: AccountKind.liability,
          icon: 'card',
          ownerId: 'me',
        ),
      ]) {
        book.addAccount(a);
      }
      final existing = PlannerItem(
        id: 'transfer',
        workspace: 'me',
        type: PlanType.bill,
        title: 'Transfer',
        amount: 10000,
        date: jan31,
        account: 'cash',
        destinationAccount: 'bank',
      );
      book.saveItem(existing);
      await tester.pumpWidget(
        BookScope(
          controller: book,
          child: MaterialApp(
            theme: buildTheme(),
            home: PlanEditor(PlanType.bill, existing: existing),
          ),
        ),
      );
      SheetSelectField<String> picker(String label) =>
          tester.widget<SheetSelectField<String>>(
            find.byWidgetPredicate(
              (w) => w is SheetSelectField<String> && w.labelText == label,
            ),
          );
      expect(
        picker('From account').options.map((e) => e.value),
        unorderedEquals(['cash', 'visa']),
      );
      expect(
        picker('To account').options.map((e) => e.value),
        isNot(contains('cash')),
      );
      picker('From account').onChanged!('visa');
      await tester.pumpAndSettle();
      expect(
        picker('To account').options.map((e) => e.value),
        isNot(contains('visa')),
      );
      final save = find.widgetWithText(FilledButton, 'Save');
      await tester.ensureVisible(save);
      await tester.tap(save);
      await tester.pumpAndSettle();
      expect(book.items.single.account, 'visa');
      expect(book.items.single.destinationAccount, 'bank');
    },
  );

  testWidgets('saving a long payment form reveals the missing name', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 500));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final book = decodeBook(null, 'Fixture');
    addTearDown(book.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: book,
        child: MaterialApp(home: const PlanEditor(PlanType.bill)),
      ),
    );
    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.ensureVisible(save);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(find.text('Enter a name').hitTestable(), findsOneWidget);
    expect(book.items, isEmpty);
  });

  testWidgets('the jewellery plan has its own advance creation flow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final book = decodeBook(null, 'Fixture');
    addTearDown(book.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: book,
        child: MaterialApp(
          theme: buildTheme(),
          home: const PlanEditor(PlanType.bill),
        ),
      ),
    );
    await tester.tap(find.byType(SheetSelectField<PaymentPreset>));
    await tester.pumpAndSettle();
    final jewellery = find.text('Offline Gold Plan').last;
    await tester.ensureVisible(jewellery);
    await tester.tap(jewellery);
    await tester.pumpAndSettle();
    final add = find.text('Add offline gold plan');
    await tester.ensureVisible(add);
    await tester.tap(add);
    await tester.pumpAndSettle();
    expect(find.text('Add offline gold plan'), findsOneWidget);
    expect(find.byType(AccountTypeField), findsNothing);
    expect(find.text('Schedule investment payments'), findsNothing);
    await tester.tap(find.byTooltip('Browse jewellers'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.widgetWithText(TextField, 'Search jewellers or schemes'),
      'gold tree',
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('GRT Jewellers'));
    await tester.pumpAndSettle();
    final scheme = find.widgetWithText(SheetSelectField<String>, 'Scheme');
    await tester.ensureVisible(scheme);
    await tester.tap(scheme);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Gold Tree').last);
    await tester.pumpAndSettle();
    expect(find.text('Plan type'), findsOneWidget);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Jeweller name'),
      'Local jeweller',
    );
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Policy or reference number'),
      'GOLD-010',
    );
    expect(find.text('Plan maturity date'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilledButton, 'Add plan'));
    await tester.pumpAndSettle();

    final account = book.accounts.singleWhere(
      (a) => a.name == 'Local jeweller · Offline Gold Plan',
    );
    expect(account.icon, 'jewellery');
    expect(account.visibility, Visibility.private);
    final details = book.offlineGoldPlanDetails(account)!;
    expect(details.jeweller, 'Local jeweller');
    expect(details.scheme, isEmpty);
    expect(details.reference, 'GOLD-010');
    final destination = find.widgetWithText(
      SheetSelectField<String>,
      'Offline Gold Plan',
    );
    await tester.ensureVisible(destination);
    await tester.tap(destination);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Local jeweller · Offline Gold Plan').last);
    await tester.pumpAndSettle();
    expect(find.text('Add offline gold plan'), findsNothing);
  });

  testWidgets('a mobile recharge preset saves a 28-day schedule', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(430, 950));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final book = decodeBook(null, 'Fixture');
    addTearDown(book.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: book,
        child: MaterialApp(
          theme: buildTheme(),
          home: const PlanEditor(PlanType.bill),
        ),
      ),
    );
    final vertical = find.byWidgetPredicate(
      (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
    );
    await tester.tap(find.byType(SheetSelectField<PaymentPreset>));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Mobile recharge').last);
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextFormField, 'Amount'), '299');
    final repeat = find.byKey(const ValueKey('bill-interval'));
    await tester.scrollUntilVisible(repeat, 160, scrollable: vertical.first);
    await tester.tap(repeat);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Every N days').last);
    await tester.pumpAndSettle();
    final save = find.widgetWithText(FilledButton, 'Save');
    await tester.scrollUntilVisible(save, 170, scrollable: vertical.first);
    await tester.tap(save);
    await tester.pumpAndSettle();
    expect(book.items.single.payment.preset, PaymentPreset.mobile);
    expect(book.items.single.payment.everyDays, 28);
    expect(book.items.single.amount, 29900);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'planned payments screen groups upcoming and completed items with summary and hidden balances',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(390, 844));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final book = decodeBook(null, 'Fixture');
      addTearDown(book.dispose);
      book.addAccount(advance);
      final today = DateUtils.dateOnly(DateTime.now());
      book.saveItem(
        PlannerItem(
          id: 'overdue-bill',
          workspace: 'me',
          type: PlanType.bill,
          title: 'Amazon Gold',
          account: 'cash',
          destinationAccount: advance.id,
          amount: 100000,
          date: today.subtract(const Duration(days: 3)),
          interval: 1,
          payment: const PlannedPayment(preset: PaymentPreset.jewellery),
        ),
      );
      book.saveItem(
        PlannerItem(
          id: 'estimate-bill',
          workspace: 'me',
          type: PlanType.bill,
          title: 'Power bill',
          account: 'cash',
          amount: 50000,
          date: today.add(const Duration(days: 5)),
          interval: 1,
          payment: const PlannedPayment(
            preset: PaymentPreset.utilities,
            variableAmount: true,
          ),
        ),
      );
      book.saveItem(
        PlannerItem(
          id: 'done-bill',
          workspace: 'me',
          type: PlanType.bill,
          title: 'Paid internet',
          account: 'cash',
          amount: 79900,
          date: today.subtract(const Duration(days: 10)),
          done: true,
        ),
      );

      await tester.pumpWidget(
        BookScope(
          controller: book,
          child: MaterialApp(
            theme: buildTheme(Brightness.light),
            home: const PlannerScreen(PlanType.bill),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Planned payments'), findsOneWidget);
      expect(find.text('Overdue and next 30 days'), findsOneWidget);
      // The overdue payment comes round again within 30 days in most months.
      final due = duePayments(
        book.items,
        DateTime(today.year, today.month, today.day + 30),
      );
      expect(
        find.text('${due.length} payments, 1 overdue, some estimated'),
        findsOneWidget,
      );
      expect(find.text('2 upcoming'), findsOneWidget);
      expect(
        find.text(money(due.fold(0, (sum, d) => sum + d.amount))),
        findsOneWidget,
      );
      expect(find.text('1 payment to confirm the amount for'), findsOneWidget);
      expect(find.text('Upcoming'), findsOneWidget);
      // The section and the payment's own status.
      expect(find.text('Completed', skipOffstage: false), findsNWidgets(2));
      expect(find.textContaining('Overdue ·'), findsOneWidget);
      expect(find.text('Est. ₹500'), findsOneWidget);
      expect(find.textContaining('Cash → Jeweller account'), findsOneWidget);

      book.toggleBalance();
      await tester.pumpAndSettle();
      expect(find.text('₹1,500'), findsNothing);
      expect(find.text('Est. ₹500'), findsNothing);
      expect(find.text('₹ ••••'), findsWidgets);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('PlanHub shows every planning feature as a tile', (tester) async {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(Brightness.light),
          home: const Scaffold(body: PlanHub()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    for (final group in [
      FeatureGroup.plan,
      FeatureGroup.owed,
      FeatureGroup.keep,
    ]) {
      final features = AppFeature.values.where((f) => f.group == group);
      for (final feature in features) {
        await tester.scrollUntilVisible(
          find.text(feature.shortTitle),
          200,
          scrollable: find.byType(Scrollable).first,
        );
      }
      // Side by side, so no two may look alike.
      expect(features.map((f) => f.color).toSet(), hasLength(features.length));
    }
  });
}
