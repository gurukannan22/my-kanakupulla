import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/bank_logo_cache.dart';
import 'package:finance_app/data/bank_logo_sources.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/ui/common/account_type_field.dart';
import 'package:finance_app/ui/common/account_identity.dart';
import 'package:finance_app/domain/planned_payment.dart';
import 'package:finance_app/ui/common/account_tile_color.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/bank_logo.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/menu_group.dart';
import 'package:finance_app/ui/finance_app/finance_app.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/accounts/accounts_screen.dart';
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
    'a shared bank keeps its logo and the product marker at each size',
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
      expect(find.byType(BankLogo), findsNWidgets(5));
      expect(find.byIcon(Icons.account_balance_outlined), findsNWidgets(2));
      expect(find.byIcon(Icons.credit_card_rounded), findsNWidgets(2));
      expect(find.byIcon(Icons.diamond_outlined), findsOneWidget);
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

    await tap(tester, find.byType(AccountTypeField));
    expect(find.text('Jewellery advance'), findsNothing);
    await tap(tester, find.text('Bank').last);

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
    await tester.binding.setSurfaceSize(const Size(390, 844));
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
    expect(find.text('IIB'), findsOneWidget);
    expect(find.text('CUB'), findsOneWidget);
    expect(logos.peek(tamilNaduGramaBankSlug), svgBytes);
    expect(find.text('Cash'), findsOneWidget);
    expect(find.byIcon(Icons.currency_rupee_rounded), findsOneWidget);
    expect(find.byIcon(Icons.credit_card_rounded), findsOneWidget);
    expect(find.byType(ProductBadge), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('Home shows investments apart from everyday accounts', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    await tester.binding.setSurfaceSize(const Size(420, 1000));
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
      (widget) => widget is MenuGroup && widget.title == 'Investments',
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
    expect(find.text('Spending bank'), findsOneWidget);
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
    expect(find.text('Account Detail'), findsOneWidget);
  });

  testWidgets('Gold has separate Digital Gold, ETF and offline plan types', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(host(app, const AddAccountScreen()));
    await tester.pumpAndSettle();

    await tap(tester, find.byType(AccountTypeField));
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
    expect(find.text('Cash'), findsOneWidget);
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
    expect(find.text('Account Detail'), findsOneWidget);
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
    expect(find.text('•••• 6789'), findsOneWidget);
    await tap(tester, find.byTooltip('Show account number'));
    expect(find.text('50100123456789'), findsOneWidget);

    await tap(tester, find.text('Copy details to share'));
    expect(copied, details.shareText());
    expect(find.text('Bank details copied.'), findsOneWidget);
  });
}
