import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/planner.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/chosen_account.dart';
import 'package:finance_app/ui/screens/dues/dues_screen.dart';
import 'package:finance_app/ui/screens/entry_form/entry_form_screen.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/screens/planner/payment_shortfall.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late AppController app;
  setUp(() {
    kUseGoogleFonts = false;
    final now = DateTime.now();
    DateTime ahead(int days) => DateTime(now.year, now.month, now.day + days);
    app = decodeBook(null, 'Owner');
    for (final (id, name, paise) in [
      ('hdfc', 'HDFC Bank', 207295),
      ('kotak', 'Kotak Bank', 809),
      ('sbi', 'State Bank', 5000000),
    ]) {
      app.addAccount(
        LedgerAccount(
          id: id,
          name: name,
          kind: AccountKind.asset,
          ownerId: 'me',
          icon: 'bank',
          openingPaise: paise,
        ),
      );
    }
    for (final (id, title, account, paise, days) in [
      ('rent', 'Apartment Rent', 'hdfc', 450000, 4),
      ('mobile', 'Mobile Recharge', 'kotak', 40000, 11),
      ('power', 'Power bill', 'sbi', 90000, 6),
    ]) {
      app.saveItem(
        PlannerItem(
          id: id,
          title: title,
          type: PlanType.bill,
          workspace: 'me',
          account: account,
          amount: paise,
          date: ahead(days),
        ),
      );
    }
  });
  tearDown(() => app.dispose());

  Future<void> show(
    WidgetTester tester,
    Widget page, {
    bool dark = false,
    double scale = 1,
    String? account,
  }) async {
    tester.view.physicalSize = const Size(360, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(dark ? Brightness.dark : Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scale),
              disableAnimations: true,
            ),
            child: child!,
          ),
          home: Scaffold(body: page),
        ),
      ),
    );
    if (account != null) {
      ProviderScope.containerOf(tester.element(find.byType(HomeScreen)))
          .read(chosenAccountProvider.notifier)
          .choose(account);
    }
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }

  Widget home() => HomeScreen(onTab: (_) {}, onAdd: () {});

  testWidgets('Home shows the first shortfall and opens the rest', (
    tester,
  ) async {
    await show(tester, home());
    expect(find.text('HDFC Bank is ₹2,427.05 short'), findsOneWidget);
    expect(find.text('Will have ₹2,072.95'), findsOneWidget);
    expect(find.text('Needs ₹4,500'), findsOneWidget);
    await tester.tap(find.text('1 more payment is short'));
    await tester.pumpAndSettle();
    expect(find.byType(ShortfallsScreen), findsOneWidget);
    expect(find.text('Kotak Bank is ₹391.91 short'), findsOneWidget);
  });

  testWidgets('an account shows only its own shortfall', (tester) async {
    await show(tester, home(), account: 'kotak');
    expect(find.text('Kotak Bank is ₹391.91 short'), findsOneWidget);
    expect(find.byType(PaymentShortfallCard), findsOneWidget);
    expect(find.textContaining('more payment'), findsNothing);
  });

  testWidgets('an account that covers its payments shows none', (tester) async {
    await show(tester, home(), account: 'sbi');
    expect(find.text('Power bill'), findsOneWidget);
    expect(find.byType(PaymentShortfallCard), findsNothing);
  });

  testWidgets('Dues shows it, and moving money starts with what is missing', (
    tester,
  ) async {
    await show(tester, const DuesScreen());
    expect(find.text('HDFC Bank is ₹2,427.05 short'), findsOneWidget);
    await tester.tap(find.text('Move money in'));
    await tester.pumpAndSettle();
    final form = tester.widget<EntryFormScreen>(find.byType(EntryFormScreen));
    expect((form.toAccountId, form.amountPaise), ('hdfc', 242705));
  });

  testWidgets('hidden balances stay hidden, also in the transfer', (
    tester,
  ) async {
    app.toggleBalance();
    await show(tester, const DuesScreen());
    expect(find.text('HDFC Bank is ₹ •••• short'), findsOneWidget);
    expect(find.textContaining('Will have'), findsNothing);
    await tester.tap(find.text('Move money in'));
    await tester.pumpAndSettle();
    expect(
      tester.widget<EntryFormScreen>(find.byType(EntryFormScreen)).amountPaise,
      isNull,
    );
  });

  testWidgets('it fits at 200% text in dark mode', (tester) async {
    await show(tester, home(), dark: true, scale: 2);
    expect(find.byType(PaymentShortfallCard), findsOneWidget);
  });
}
