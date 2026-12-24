import 'dart:typed_data';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/device_services.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/card_catalogue.dart';
import 'package:finance_app/domain/first_setup.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/domain/statement_line.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/card_catalogue_picker.dart';
import 'package:finance_app/ui/screens/home/home_screen.dart';
import 'package:finance_app/ui/screens/import_review/import_review.dart';
import 'package:finance_app/ui/screens/setup/setup_screen.dart';
import 'package:finance_app/ui/shell/capture_request_opener.dart';
import 'package:finance_app/ui/shell/first_setup_opener.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart' hide Visibility;
import 'package:flutter_test/flutter_test.dart';

class _Device implements DeviceServices {
  final read = <String>[];

  @override
  Future<PickedStatement?> readStatement(
    SharedFile file, {
    required bool card,
    required AskPassword askPassword,
    required AskColumns askColumns,
  }) async {
    read.add(file.name);
    return PickedStatement(
      source: file.name,
      lines: [
        _line('TEA', -2000, 1),
        _line('SALARY', 5000000, 2),
        _line('ATM WDL', -100000, 3),
      ],
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

StatementLine _line(String text, int paise, int day) =>
    StatementLine('$text$day', DateTime(2026, 12, day), text, paise);

final _file = (name: 'dec.pdf', bytes: Uint8List.fromList([1]));

LedgerAccount _bank(String id, [String name = 'My bank']) => LedgerAccount(
  id: id,
  name: name,
  kind: AccountKind.asset,
  ownerId: 'me',
  visibility: Visibility.private,
  icon: 'bank',
);

void main() {
  late AppController app;
  late _Device device;
  setUp(() {
    kUseGoogleFonts = false;
    app = decodeBook(null, 'Fixture');
    device = _Device();
  });

  Future<void> open(
    WidgetTester tester,
    Widget page, {
    double text = 1,
    bool dark = false,
    bool signedIn = false,
  }) async {
    tester.view.physicalSize = const Size(360, 760);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    addTearDown(app.dispose);
    await tester.pumpWidget(
      BookScope(
        controller: app,
        overrides: [
          deviceServicesProvider.overrideWithValue(device),
          justSignedInProvider.overrideWithValue(signedIn),
          cardCatalogueProvider.overrideWith(
            (ref) async => const CardCatalogue([
              CatalogueCard(bank: 'HDFC Bank', name: 'Millennia'),
              CatalogueCard(bank: 'ICICI Bank', name: 'Amazon Pay'),
            ]),
          ),
        ],
        child: MaterialApp(
          theme: buildTheme(dark ? Brightness.dark : Brightness.light),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context)
                .copyWith(textScaler: TextScaler.linear(text)),
            child: child!,
          ),
          home: page,
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.ensureVisible(finder);
    await tester.pumpAndSettle();
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  test('common banks come first and short names find them', () {
    expect(setupBanks().take(2), ['State Bank of India', 'HDFC Bank']);
    expect(setupBanks().toSet(), hasLength(setupBanks().length));
    expect(setupBanks('sbi').first, 'State Bank of India');
    expect(setupBanks('hdfc'), ['HDFC Bank']);
    expect(setupBanks('zzz'), isEmpty);
  });

  test('cards of the ticked banks come first, with a plain one', () {
    const list = CardCatalogue([
      CatalogueCard(bank: 'HDFC Bank', name: 'Millennia'),
      CatalogueCard(bank: 'ICICI Bank', name: 'Amazon Pay'),
    ]);
    expect(setupCards(list, ['ICICI Bank', 'Canara Bank']).map((c) => c.name), [
      'Amazon Pay',
      'ICICI Bank card',
      'Canara Bank card',
      'Millennia',
    ]);
  });

  test('rows that move money between own accounts are recognised', () {
    for (final text in [
      'ATM WDL 123',
      'CREDIT CARD PAYMENT',
      'NEFT-ZERODHA',
      'UPI/SELF/123',
    ]) {
      expect(looksLikeTransfer(text), isTrue, reason: text);
    }
    for (final text in ['TEA STALL', 'SALARY DEC', 'BOOKMYSHOW']) {
      expect(looksLikeTransfer(text), isFalse, reason: text);
    }
  });

  testWidgets('setup adds ticked banks and cards with their balances', (
    tester,
  ) async {
    await open(tester, const SetupScreen());
    await tap(tester, find.text('HDFC Bank'));
    await tap(tester, find.text('Next · 1 bank'));
    await tap(tester, find.text('Millennia'));
    await tap(tester, find.text('Next · 1 card'));
    await tester.enterText(
      find.byKey(const ValueKey('bank:HDFC Bank')),
      '2500',
    );
    await tester.enterText(
      find.byKey(const ValueKey('card:HDFC Bank Millennia')),
      '900',
    );
    await tap(tester, find.text('Add 2 accounts'));
    expect(find.text('Accounts added'), findsOneWidget);
    final bank = app.activeAccounts.firstWhere((a) => a.icon == 'bank');
    final card = app.activeAccounts.firstWhere((a) => a.icon == 'card');
    expect(bank.bankDetails?.bankName, 'HDFC Bank');
    expect(accountBalance(bank, app.transactions), 250000);
    expect(accountBalance(card, app.transactions), -90000);
    expect(card.cardDetails?.catalogueCard, 'Millennia');
  });

  testWidgets('every setup step can be skipped and nothing is saved', (
    tester,
  ) async {
    await open(tester, const SetupScreen());
    final before = app.activeAccounts.length;
    await tap(tester, find.text('HDFC Bank'));
    await tap(tester, find.text('Skip'));
    await tap(tester, find.text('Skip'));
    expect(find.text('Import a statement'), findsOneWidget);
    expect(app.activeAccounts, hasLength(before));
  });

  testWidgets('back returns a step and asks before ticks are lost', (
    tester,
  ) async {
    await open(tester, const SetupScreen());
    await tap(tester, find.text('HDFC Bank'));
    await tap(tester, find.text('Next · 1 bank'));
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Your banks'), findsOneWidget);
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(find.text('Discard changes?'), findsOneWidget);
  });

  for (final dark in [false, true]) {
    testWidgets('setup fits at 200% text, dark: $dark', (tester) async {
      app.addAccount(_bank('b', 'Canara Bank'));
      await open(tester, const SetupScreen(), text: 2, dark: dark);
      expect(tester.takeException(), isNull);
      await tap(tester, find.text('HDFC Bank'));
      await tap(tester, find.textContaining('Next'));
      await tap(tester, find.text('Millennia'));
      await tap(tester, find.textContaining('Next'));
      await tap(tester, find.text('Add 2 accounts'));
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets('setup opens by itself only after signing in to an empty book', (
    tester,
  ) async {
    await open(
      tester,
      const FirstSetupOpener(child: Scaffold()),
      signedIn: true,
    );
    expect(find.byType(SetupScreen), findsOneWidget);
  });

  testWidgets('setup stays away from a book that has accounts', (tester) async {
    app.addAccount(_bank('b'));
    await open(
      tester,
      const FirstSetupOpener(child: Scaffold()),
      signedIn: true,
    );
    expect(find.byType(SetupScreen), findsNothing);
  });

  testWidgets('Home shows the first steps until they are done or hidden', (
    tester,
  ) async {
    await open(
      tester,
      Scaffold(
        body: HomeScreen(onTab: (_) {}, onAdd: () {}),
      ),
    );
    expect(find.text('Start here'), findsOneWidget);
    expect(find.text('Set up all my accounts'), findsOneWidget);
    app.addAccount(_bank('b'));
    await tester.pumpAndSettle();
    expect(find.text('Set up all my accounts'), findsNothing);
    await tap(tester, find.text('Hide'));
    expect(find.text('Start here'), findsNothing);
  });

  testWidgets('a shared statement adds all new rows, and undo removes them', (
    tester,
  ) async {
    app.addAccount(_bank('b'));
    app.addAccount(_bank('c', 'Other bank'));
    app.requestSharedStatement(_file);
    await open(tester, const CaptureRequestOpener(child: Scaffold()));
    expect(find.byType(ImportReview), findsOneWidget);
    expect(device.read, isEmpty);
    expect(find.textContaining('dec.pdf is ready'), findsOneWidget);
    await tap(tester, find.text('Choose an account'));
    await tap(tester, find.text('My bank').last);
    expect(device.read, ['dec.pdf']);
    // The cash withdrawal could be a transfer, so it is left to the owner.
    expect(find.text('Check these'), findsOneWidget);
    await tap(tester, find.text('Add all 2 new rows'));
    expect(app.transactions, hasLength(2));
    expect(
      accountBalance(
        app.activeAccounts.firstWhere((a) => a.id == 'b'),
        app.transactions,
      ),
      4998000,
    );
    expect(find.text('Already added'), findsOneWidget);
    expect(find.text('TEA'), findsNothing);
    await tap(tester, find.text('Undo import'));
    expect(app.transactions, isEmpty);
    expect(find.text('Add all 2 new rows'), findsOneWidget);
  });

  testWidgets('a shared file that cannot be read says what to do', (
    tester,
  ) async {
    app.addAccount(_bank('b'));
    await open(tester, ImportReview(file: (name: '', bytes: Uint8List(0))));
    expect(find.textContaining('could not be opened'), findsOneWidget);
    expect(device.read, isEmpty);
  });
}
