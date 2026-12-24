import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/bank_logo_cache.dart';
import 'package:finance_app/data/bank_logo_sources.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/gold_investment.dart';
import 'package:finance_app/domain/investment_product.dart';
import 'package:finance_app/ui/common/account_type_field.dart';
import 'package:finance_app/ui/common/account_identity.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/ui/common/account_tile_color.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/bank_logo.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/gold_investment_fields.dart';
import 'package:finance_app/ui/common/ledger_icons.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/finance_app/finance_app.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/accounts/accounts_screen.dart';
import 'package:finance_app/ui/screens/account_detail/edit_account_screen.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bank_logo_test.dart' show MemoryStore, svgBytes;

const details = BankDetails(
  bankName: 'HDFC Bank',
  accountType: 'Savings',
  holderName: 'Asha Rao',
  accountNumber: '50100123456789',
  ifsc: 'HDFC0001234',
  branch: 'Adyar',
  upiId: 'asha@okhdfcbank',
  customerId: '12345678',
  crn: '998877',
);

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
  test('bank details survive saving and loading the book', () {
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(
      const LedgerAccount(
        id: 'hdfc',
        name: 'HDFC',
        kind: AccountKind.asset,
        ownerId: 'me',
        bankDetails: details,
      ),
    );
    final restored = decodeBook(encodeBook(app), 'Fixture');
    addTearDown(restored.dispose);
    final saved = restored.accounts.firstWhere((a) => a.id == 'hdfc');
    expect(saved.bankDetails?.toJson(), details.toJson());
  });

  test('share text leaves out login identifiers', () {
    final text = details.shareText();
    expect(text, contains('Account number: 50100123456789'));
    expect(text, contains('IFSC: HDFC0001234'));
    expect(text, contains('UPI ID: asha@okhdfcbank'));
    expect(text, isNot(contains('CRN')));
    expect(text, isNot(contains('Customer ID')));
    expect(maskAccountNumber('50100123456789'), '•••• 6789');
    expect(BankDetails.fromJson({'bank': '  '}), isNull);
  });

  testWidgets(
    'investment subtype fields persist through create, reopen and edit',
    (tester) async {
      kUseGoogleFonts = false;
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      await tester.pumpWidget(host(app, const AddAccountScreen()));
      expect(find.text('Fixed deposit (FD)'), findsNothing);
      await tap(tester, find.text('Investment'));
      final type = find.byWidgetPredicate(
        (w) =>
            w is SheetSelectField<String> && w.labelText == 'Investment type',
      );
      await tap(tester, type);
      await tap(tester, find.text('Mutual fund').last);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Scheme name'),
        'Index fund',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Folio number'),
        'MF-123',
      );
      await tap(tester, find.widgetWithText(FilledButton, 'Add account'));
      final restored = decodeBook(encodeBook(app), 'Fixture');
      addTearDown(restored.dispose);
      final investment = restored.accounts.singleWhere(
        (a) => a.icon == 'invest',
      );
      expect(investment.investmentProduct?.label, 'Mutual fund');
      expect(investment.bankDetails?.investmentReference, 'MF-123');
      await tester.pumpWidget(
        host(restored, EditAccountScreen(account: investment)),
      );
      expect(find.widgetWithText(TextFormField, 'Index fund'), findsOneWidget);
      await tap(tester, type);
      await tap(tester, find.text('Shares').last);
      expect(find.text('MF-123'), findsNothing);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Trading symbol'),
        'TEST',
      );
      await tap(tester, find.widgetWithText(FilledButton, 'Save'));
      final edited = restored.accounts.singleWhere(
        (a) => a.id == investment.id,
      );
      expect(edited.investmentProduct?.label, 'Shares');
      expect(edited.bankDetails?.investmentReference, 'TEST');
    },
  );

  testWidgets('investment products and gold types use distinct icons', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final icons = <IconData>{};
    for (final product in InvestmentProduct.values) {
      final icon = investmentProductIcon(product);
      icons.add(icon);
      final account = LedgerAccount(
        id: product.name,
        ownerId: 'me',
        name: product.label,
        kind: AccountKind.asset,
        icon: 'invest',
        bankDetails: BankDetails(investmentProduct: product.name),
      );
      expect(accountIcon(product.name), icon);
      expect(ledgerAccountIcon(account), icon);
    }
    expect(icons, hasLength(InvestmentProduct.values.length));
    expect(goldTypeIcon(GoldInvestmentType.digital), Icons.diamond_outlined);
    expect(
      goldTypeIcon(GoldInvestmentType.etf),
      Icons.candlestick_chart_outlined,
    );
    expect(
      goldTypeIcon(GoldInvestmentType.offlinePlan),
      Icons.storefront_outlined,
    );

    const ppf = LedgerAccount(
      id: 'ppf',
      ownerId: 'me',
      name: 'PPF Account',
      kind: AccountKind.asset,
      icon: 'invest',
      bankDetails: BankDetails(
        investmentProduct: 'ppf',
        investmentDescription: 'SBI',
      ),
    );
    const mf = LedgerAccount(
      id: 'mf',
      ownerId: 'me',
      name: 'Nifty 50',
      kind: AccountKind.asset,
      icon: 'invest',
      bankDetails: BankDetails(
        investmentProduct: 'mutualFund',
        investmentDescription: 'HDFC Index Fund',
      ),
    );
    expect(bankNameForAccount(ppf), 'State Bank of India');
    expect(bankNameForAccount(mf), isNull);

    final source = BankLogoCache.test(MemoryStore(), (_) async => null);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [bankLogoSourceProvider.overrideWithValue(source)],
        child: MaterialApp(
          theme: buildTheme(),
          home: Scaffold(
            body: Column(
              children: [
                AccountTypeField(value: 'mutualFund', onChanged: (_) {}),
                GoldTypeField(
                  type: GoldInvestmentType.etf,
                  onChanged: (_) {},
                  personal: true,
                ),
                const AccountBadge(mf, size: 32),
                const AccountBadge(ppf, size: 32),
                const AccountLabel(ppf),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.byIcon(Icons.pie_chart_outline_rounded), findsNWidgets(2));
    expect(find.byIcon(Icons.candlestick_chart_outlined), findsOneWidget);
    expect(find.byIcon(Icons.shield_outlined), findsNWidgets(2));
    expect(find.byType(BankLogo), findsNWidgets(2));
  });

  testWidgets(
    'badges mark the type on the logo; labels put it at the right end',
    (tester) async {
      final source = BankLogoCache.test(MemoryStore(), (_) async => null);
      const bank = LedgerAccount(
        id: 'bank',
        name: 'HDFC Bank',
        ownerId: 'me',
        kind: AccountKind.asset,
      );
      const card = LedgerAccount(
        id: 'card',
        name: 'HDFC Bank',
        ownerId: 'me',
        kind: AccountKind.liability,
        icon: 'card',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [bankLogoSourceProvider.overrideWithValue(source)],
          child: const MaterialApp(
            home: Row(
              children: [
                AccountBadge(bank, size: 24),
                AccountBadge(card, size: 40),
                AccountBadge(bank, size: 40, preset: PaymentPreset.digitalGold),
                SizedBox(width: 200, child: AccountLabel(card)),
                Expanded(
                  child: AccountCaption(
                    accounts: [bank, card],
                    caption: Text('Transfer'),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(BankLogo), findsNWidgets(6));
      // Badges carry a corner marker again.
      expect(find.byIcon(Icons.account_balance_outlined), findsWidgets);
      expect(find.byIcon(Icons.diamond_outlined), findsOneWidget);
      // The label shows a clean logo and its type at the right end.
      final label = find.byType(AccountLabel);
      expect(find.byType(TypeMarker), findsOneWidget);
      expect(
        find.descendant(
          of: label,
          matching: find.byIcon(Icons.credit_card_rounded),
        ),
        findsOneWidget,
      );
      expect(
        tester.getCenter(find.byType(TypeMarker)).dx,
        greaterThan(tester.getCenter(find.text('HDFC Bank').first).dx),
      );
    },
  );

  testWidgets('picking a bank fills the name and saves the details', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(host(app, const AddAccountScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Jewellery advance'), findsNothing);
    await tap(tester, find.text('Bank').first);

    await tap(tester, find.byKey(const ValueKey('bank-picker')));
    await tester.enterText(
      find.widgetWithText(TextField, 'Search banks'),
      'hdfc',
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('HDFC Bank'));
    expect(find.widgetWithText(TextFormField, 'HDFC Bank'), findsOneWidget);

    await tap(tester, find.byKey(const ValueKey('bank-account-type')));
    expect(find.text('Fixed deposit'), findsNothing);
    expect(find.text('Recurring deposit'), findsNothing);
    await tap(tester, find.text('Savings'));
    expect(find.byKey(const ValueKey('bank-ifsc')), findsNothing);
    await tap(tester, find.text('Add optional bank details'));
    await tester.enterText(
      find.byKey(const ValueKey('bank-account-number')),
      '50100123456789',
    );
    await tester.enterText(find.byKey(const ValueKey('bank-ifsc')), 'hdfc000');
    await tap(tester, find.widgetWithText(FilledButton, 'Add account'));
    expect(find.text('Enter a valid IFSC, like HDFC0001234'), findsOneWidget);

    await tester.enterText(
      find.byKey(const ValueKey('bank-ifsc')),
      'hdfc0001234',
    );
    await tap(tester, find.widgetWithText(FilledButton, 'Add account'));
    final saved = app.accounts.last;
    expect(saved.name, 'HDFC Bank');
    expect(saved.bankDetails?.bankName, 'HDFC Bank');
    expect(saved.bankDetails?.accountType, 'Savings');
    expect(saved.bankDetails?.ifsc, 'HDFC0001234');
    expect(tester.takeException(), isNull);
  });

  testWidgets('picker offers monograms for banks without usable logos', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(host(app, const AddAccountScreen()));
    await tester.pumpAndSettle();

    await tap(tester, find.byKey(const ValueKey('bank-picker')));
    final search = find.widgetWithText(TextField, 'Search banks');
    for (final (query, bank, initials) in [
      ('Indusind', 'IndusInd Bank', 'IIB'),
      ('Citi Union', 'City Union Bank', 'CUB'),
    ]) {
      await tester.enterText(search, query);
      await tester.pumpAndSettle();
      final row = find.widgetWithText(ListTile, bank);
      expect(
        find.descendant(of: row, matching: find.text(initials)),
        findsOneWidget,
      );
    }
    await tap(tester, find.text('City Union Bank'));
    expect(
      find.widgetWithText(TextFormField, 'City Union Bank'),
      findsOneWidget,
    );

    await tap(tester, find.byKey(const ValueKey('bank-picker')));
    await tester.enterText(search, 'Tamilnadu');
    await tester.pumpAndSettle();
    await tap(tester, find.text('Tamil Nadu Grama Bank'));
    expect(
      find.widgetWithText(TextFormField, 'Tamil Nadu Grama Bank'),
      findsOneWidget,
    );
  });

  test('Home takes the bank colour over a previously saved tile colour', () {
    const hdfc = LedgerAccount(
      id: 'bank',
      ownerId: 'me',
      name: 'Savings account',
      kind: AccountKind.asset,
      colorValue: 0xFFFFDD00,
      bankDetails: BankDetails(bankName: 'hdfc'),
    );
    expect(homeAccountTileColor(hdfc, 0), bankColor('HDFC Bank'));
    const brighter = LedgerAccount(
      id: 'bright',
      ownerId: 'me',
      name: 'Bank of Baroda',
      kind: AccountKind.asset,
    );
    final luminance = homeAccountTileColor(brighter, 0).computeLuminance();
    expect(1.05 / (luminance + .05), greaterThanOrEqualTo(4.5));
  });

  testWidgets('Home grid uses logos and monograms for identified banks', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(
      const LedgerAccount(
        id: 'salary',
        ownerId: 'me',
        name: 'Salary account',
        kind: AccountKind.asset,
        bankDetails: details,
      ),
    );
    app.addAccount(
      const LedgerAccount(
        id: 'tn',
        ownerId: 'me',
        name: 'Tamilnadu Grama Bank',
        kind: AccountKind.asset,
      ),
    );
    app.addAccount(
      const LedgerAccount(
        id: 'card',
        ownerId: 'me',
        name: 'Amazon Pay',
        kind: AccountKind.liability,
        cardDetails: CardDetails(providerBank: 'ICICI Bank'),
      ),
    );
    app.addAccount(
      const LedgerAccount(
        id: 'indusind',
        ownerId: 'me',
        name: 'Savings',
        kind: AccountKind.asset,
        bankDetails: BankDetails(bankName: 'IndusInd Bank'),
      ),
    );
    app.addAccount(
      const LedgerAccount(
        id: 'city-union',
        ownerId: 'me',
        name: 'City Union Bank',
        kind: AccountKind.asset,
      ),
    );
    final logos = BankLogoCache.test(MemoryStore(), (_) async => svgBytes);
    await tester.binding.setSurfaceSize(const Size(390, 1400));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(FinanceApp(controller: app, bankLogos: logos));
    await tester.pumpAndSettle();

    expect(
      tester
          .widgetList<BankLogo>(find.byType(BankLogo))
          .map((logo) => logo.bank),
      unorderedEquals([
        'HDFC Bank',
        'Tamil Nadu Grama Bank',
        'ICICI Bank',
        'IndusInd Bank',
        'City Union Bank',
      ]),
    );
    // IndusInd and City Union now load square icons from their own sites.
    expect(logos.peek(bankSlug('IndusInd Bank')), svgBytes);
    expect(logos.peek(bankSlug('City Union Bank')), svgBytes);
    expect(logos.peek(tamilNaduGramaBankSlug), svgBytes);
    // The account strip and My accounts.
    expect(find.text('Cash'), findsNWidgets(2));
    expect(find.byIcon(Icons.currency_rupee_rounded), findsOneWidget);
    expect(find.byIcon(Icons.credit_card_rounded), findsOneWidget);
    expect(find.byType(ProductBadge), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home shows investments apart from everyday accounts', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    // Tall enough to hold every Home section without scrolling.
    await tester.binding.setSurfaceSize(const Size(420, 3200));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    for (final (icon, name) in [
      ('bank', 'Spending bank'),
      ('invest', 'Index fund'),
      ('rd', 'Monthly deposit'),
      ('fd', 'Fixed deposit'),
      ('gold', 'Gold holding'),
      ('jewellery', 'Jeweller advance'),
    ]) {
      app.addAccount(
        LedgerAccount(
          id: icon,
          ownerId: 'me',
          name: name,
          kind: AccountKind.asset,
          icon: icon,
        ),
      );
    }
    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pumpAndSettle();

    final investments = find.byWidgetPredicate(
      (widget) => widget.runtimeType.toString() == '_HomeInvestments',
    );
    expect(investments, findsOneWidget);
    for (final name in [
      'Index fund',
      'Monthly deposit',
      'Fixed deposit',
      'Gold holding',
    ]) {
      expect(find.text(name), findsOneWidget);
      expect(
        find.descendant(of: investments, matching: find.text(name)),
        findsOneWidget,
      );
    }
    // The account strip and My accounts.
    expect(find.text('Spending bank'), findsNWidgets(2));
    expect(
      find.descendant(of: investments, matching: find.text('Spending bank')),
      findsNothing,
    );
    expect(
      find.descendant(of: investments, matching: find.text('Gold')),
      findsOneWidget,
    );
    expect(
      find.descendant(of: investments, matching: find.text('Jeweller advance')),
      findsOneWidget,
    );
    await tap(tester, find.text('Fixed deposit'));
    expect(find.text('Current balance'), findsOneWidget);
  });

  testWidgets('Gold has separate Digital Gold, ETF and offline plan types', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(host(app, const AddAccountScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Gold'), findsNothing);
    await tap(tester, find.text('Investment'));
    await tap(
      tester,
      find.widgetWithText(SheetSelectField<String>, 'Investment type'),
    );
    await tap(tester, find.text('Gold').last);
    await tap(tester, find.text('Gold type'));
    expect(find.text('Digital Gold'), findsOneWidget);
    expect(find.text('Offline Gold Plan'), findsOneWidget);
    expect(find.text('Gold BeES'), findsNothing);
    await tap(tester, find.text('Gold ETF').last);
    expect(find.text('Policy or reference number'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Account name'),
      'ETF holding',
    );
    await tap(tester, find.widgetWithText(FilledButton, 'Add account'));
    expect(app.accounts.last.icon, 'gold-etf');
  });

  testWidgets('Digital Gold saves the platform picked from its own list', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(host(app, const AddAccountScreen()));
    await tester.pumpAndSettle();

    expect(find.text('Gold'), findsNothing);
    await tap(tester, find.text('Investment'));
    await tap(
      tester,
      find.widgetWithText(SheetSelectField<String>, 'Investment type'),
    );
    await tap(tester, find.text('Gold').last);
    await tap(tester, find.text('Gold type'));
    await tap(tester, find.text('Digital Gold').last);
    await tap(tester, find.byKey(const ValueKey('bank-picker')));
    expect(find.text('Gold providers'), findsNWidgets(2)); // chip + header
    expect(find.text('HDFC Bank'), findsNothing);
    await tester.enterText(
      find.widgetWithText(TextField, 'Search gold platforms'),
      'jar',
    );
    await tester.pumpAndSettle();
    expect(find.text('Gold from SafeGold'), findsOneWidget);
    await tap(tester, find.text('Jar'));
    expect(find.widgetWithText(TextFormField, 'Jar · Digital Gold'), findsOne);
    await tap(tester, find.widgetWithText(FilledButton, 'Add account'));
    expect(app.accounts.last.icon, 'digital-gold');
    expect(app.accounts.last.bankDetails?.bankName, 'Jar');
  });

  testWidgets('Accounts hides ledger categories and shows bank logos', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    for (final (name, kind, icon) in [
      ('Income', AccountKind.income, 'bank'),
      ('Expenses', AccountKind.expense, 'bank'),
      ('Opening equity', AccountKind.equity, 'bank'),
      ('hdfc', AccountKind.asset, 'bank'),
      ('HDFC BANK', AccountKind.asset, 'bank'),
      ('ICICI', AccountKind.liability, 'card'),
    ]) {
      app.addAccount(
        LedgerAccount(
          id: name,
          ownerId: 'me',
          name: name,
          kind: kind,
          icon: icon,
        ),
      );
    }
    final logos = BankLogoCache.test(MemoryStore(), (_) async => svgBytes);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [bankLogoSourceProvider.overrideWithValue(logos)],
        child: BookScope(
          controller: app,
          child: MaterialApp(theme: buildTheme(), home: const AccountsScreen()),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Income'), findsNothing);
    expect(find.text('Expenses'), findsNothing);
    expect(find.text('Opening equity'), findsNothing);
    // The group and the account in it.
    expect(find.text('Cash'), findsNWidgets(2));
    expect(
      tester
          .widgetList<BankLogo>(find.byType(BankLogo))
          .map((logo) => logo.bank),
      unorderedEquals(['HDFC Bank', 'HDFC Bank', 'ICICI Bank']),
    );
    expect(logos.peek('hdfc-bank'), svgBytes);
    expect(logos.peek('icici-bank'), svgBytes);
    expect(app.ledger.accountsFor('me'), hasLength(7));

    await tap(tester, find.text('HDFC BANK'));
    expect(find.text('Current balance'), findsOneWidget);
    expect(tester.widget<BankLogo>(find.byType(BankLogo)).bank, 'HDFC Bank');
    await tap(tester, find.byTooltip('Edit account'));
    expect(tester.widget<BankLogo>(find.byType(BankLogo)).bank, 'HDFC Bank');
    await tap(tester, find.byTooltip('Close'));
    await tester.pageBack();
    await tester.pumpAndSettle();

    await tap(tester, find.text('ICICI'));
    expect(tester.widget<BankLogo>(find.byType(BankLogo)).bank, 'ICICI Bank');
  });

  testWidgets('Other bank lets the owner type the name', (tester) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(host(app, const AddAccountScreen()));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).first, 'Village bank');
    await tap(tester, find.byKey(const ValueKey('bank-picker')));
    await tester.enterText(
      find.widgetWithText(TextField, 'Search banks'),
      'Mylapore Co-op Bank',
    );
    await tester.pumpAndSettle();
    expect(find.text('No bank matches "Mylapore Co-op Bank".'), findsOneWidget);
    await tap(tester, find.text('Other bank'));
    expect(
      find.widgetWithText(TextFormField, 'Mylapore Co-op Bank'),
      findsOneWidget,
    );
    await tap(tester, find.widgetWithText(FilledButton, 'Add account'));
    final saved = app.accounts.last;
    expect(saved.name, 'Village bank');
    expect(saved.bankDetails?.bankName, 'Mylapore Co-op Bank');
  });

  testWidgets('Account Detail shows details and copies them to share', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(
      const LedgerAccount(
        id: 'hdfc',
        name: 'Salary account',
        kind: AccountKind.asset,
        ownerId: 'me',
        bankDetails: details,
      ),
    );
    String? copied;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      SystemChannels.platform,
      (call) async {
        if (call.method == 'Clipboard.setData') {
          copied = (call.arguments as Map)['text'] as String;
        }
        return null;
      },
    );
    await tester.pumpWidget(
      host(
        app,
        const AccountDetailScreen(accountId: 'hdfc', workspaceId: 'me'),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Bank details'), findsOneWidget);
    expect(find.text('HDFC Bank · Savings'), findsOneWidget);
    expect(find.text('50100123456789'), findsNothing);
    await tap(tester, find.byTooltip('Show account number'));
    expect(find.text('50100123456789'), findsOneWidget);

    await tester.drag(find.byType(Scrollable).first, const Offset(0, 900));
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Copy details to share'));
    expect(copied, details.shareText());
    expect(find.text('Bank details copied.'), findsOneWidget);
  });
}
