import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/data/bank_logo_cache.dart';
import 'package:finance_app/data/bank_logo_sources.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/ui/common/app_scope.dart';
import 'package:finance_app/ui/common/bank_logo.dart';
import 'package:finance_app/ui/common/device_scope.dart';
import 'package:finance_app/ui/finance_app/finance_app.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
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

Widget host(AppController app, Widget home) => DeviceScope(
  bankLogos: BankLogoCache.test(MemoryStore(), (_) async => null),
  child: AppScope(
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

  testWidgets('picking a bank fills the name and saves the details', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    await tester.pumpWidget(host(app, const AddAccountScreen()));
    await tester.pumpAndSettle();

    await tap(tester, find.byKey(const ValueKey('bank-picker')));
    await tester.enterText(
      find.widgetWithText(TextField, 'Search banks'),
      'hdfc',
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('HDFC Bank'));
    expect(find.widgetWithText(TextFormField, 'HDFC Bank'), findsOneWidget);

    await tap(tester, find.text('Savings'));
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
        'Tamilnadu Grama Bank',
        'ICICI Bank',
        'IndusInd Bank',
        'City Union Bank',
      ]),
    );
    expect(find.text('IIB'), findsOneWidget);
    expect(find.text('CUB'), findsOneWidget);
    expect(logos.peek(tamilNaduGramaBankSlug), svgBytes);
    expect(find.text('Cash'), findsOneWidget);
    expect(tester.takeException(), isNull);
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
