import 'package:finance_app/data/bank_logo_cache.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/card_catalogue.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/common/account_type_field.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/common/bank_fields.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/common/card_catalogue_picker.dart';
import 'package:finance_app/ui/common/card_fields.dart';
import 'package:finance_app/ui/common/jeweller_picker.dart';
import 'package:finance_app/ui/common/sheet_select_field.dart';
import 'package:finance_app/ui/common/transaction_form_parts.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

import 'bank_logo_test.dart' show MemoryStore;

void main() {
  setUp(() => kUseGoogleFonts = false);

  testWidgets(
    'BankPicker places category chips and search bar at the bottom and avoids overflow with keyboard open',
    (tester) async {
      final logos = BankLogoCache.test(MemoryStore(), (_) async => null);
      var keyboardBottom = 0.0;
      late StateSetter rebuildHost;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [bankLogoSourceProvider.overrideWithValue(logos)],
          child: StatefulBuilder(
            builder: (context, setState) {
              rebuildHost = setState;
              return MediaQuery(
                data: MediaQueryData(
                  size: const Size(412, 800),
                  viewInsets: EdgeInsets.only(bottom: keyboardBottom),
                ),
                child: MaterialApp(
                  theme: buildTheme(),
                  home: Scaffold(
                    body: Builder(
                      builder: (context) => TextButton(
                        onPressed: () =>
                            showBankPicker(context, product: 'loan'),
                        child: const Text('open'),
                      ),
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final listTop = tester.getTopLeft(find.text('State Bank of India')).dy;
      final chipsTop = tester
          .getTopLeft(find.byKey(const ValueKey('provider-sections')))
          .dy;
      final searchTop = tester
          .getTopLeft(find.byKey(const ValueKey('bank-picker-search')))
          .dy;
      expect(chipsTop, greaterThan(listTop));
      expect(searchTop, greaterThan(chipsTop));

      // Filtering and clearing search works from the bottom dock.
      await tester.enterText(
        find.byKey(const ValueKey('bank-picker-search')),
        'bajaj',
      );
      await tester.pumpAndSettle();
      expect(find.text('Bajaj Finance'), findsOneWidget);
      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      expect(find.text('State Bank of India'), findsOneWidget);

      // Opening software keyboard pushes the bottom dock up cleanly with no overflow.
      rebuildHost(() => keyboardBottom = 280);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      final searchBottomWithKeyboard = tester
          .getBottomLeft(find.byKey(const ValueKey('bank-picker-search')))
          .dy;
      expect(searchBottomWithKeyboard, lessThanOrEqualTo(800 - 280));
    },
  );

  testWidgets(
    'CardCataloguePicker shows bank chips and search bar at the bottom',
    (tester) async {
      final logos = BankLogoCache.test(MemoryStore(), (_) async => null);
      CatalogueCard? picked;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            bankLogoSourceProvider.overrideWithValue(logos),
            cardCatalogueProvider.overrideWith(
              (ref) async => const CardCatalogue([
                CatalogueCard(bank: 'Axis Bank', name: 'Magnus Credit Card'),
                CatalogueCard(bank: 'HDFC Bank', name: 'Regalia Credit Card'),
                CatalogueCard(
                  bank: 'ICICI Bank',
                  name: 'ICICI Bank Coral RuPay Credit Card',
                ),
              ]),
            ),
          ],
          child: MaterialApp(
            theme: buildTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () async =>
                      picked = await showCardCataloguePicker(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final listTop = tester.getTopLeft(find.text('Magnus Credit Card')).dy;
      final chipsTop = tester
          .getTopLeft(find.byKey(const ValueKey('card-bank-chips')))
          .dy;
      final searchTop = tester
          .getTopLeft(find.byKey(const ValueKey('card-catalogue-search')))
          .dy;
      expect(chipsTop, greaterThan(listTop));
      expect(searchTop, greaterThan(chipsTop));

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('card-bank-chips')),
          matching: find.text('ICICI Bank'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Magnus Credit Card'), findsNothing);
      await tester.tap(find.text('ICICI Bank Coral RuPay Credit Card'));
      await tester.pumpAndSettle();
      expect(picked?.bank, 'ICICI Bank');
    },
  );

  testWidgets(
    'JewellerPicker places region chips and search bar at the bottom',
    (tester) async {
      final logos = BankLogoCache.test(MemoryStore(), (_) async => null);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [bankLogoSourceProvider.overrideWithValue(logos)],
          child: MaterialApp(
            theme: buildTheme(),
            home: Scaffold(
              body: Builder(
                builder: (context) => TextButton(
                  onPressed: () => showJewellerPicker(context),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final listTop = tester.getTopLeft(find.text('GRT Jewellers')).dy;
      final chipsTop = tester
          .getTopLeft(find.byKey(const ValueKey('jeweller-regions')))
          .dy;
      final searchTop = tester
          .getTopLeft(find.byKey(const ValueKey('jeweller-picker-search')))
          .dy;
      expect(chipsTop, greaterThan(listTop));
      expect(searchTop, greaterThan(chipsTop));

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('jeweller-regions')),
          matching: find.text('Pan-India'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('GRT Jewellers'), findsNothing);
      expect(find.text('Tanishq (Titan Company)'), findsOneWidget);
    },
  );

  testWidgets(
    'CoBrandPicker and SheetSelectField anchor search and category chips at the bottom',
    (tester) async {
      final logos = BankLogoCache.test(MemoryStore(), (_) async => null);
      final cardDraft = CardDetailsDraft();
      var accountType = 'mutualFund';
      await tester.pumpWidget(
        ProviderScope(
          overrides: [bankLogoSourceProvider.overrideWithValue(logos)],
          child: MaterialApp(
            theme: buildTheme(),
            home: Scaffold(
              body: SingleChildScrollView(
                child: StatefulBuilder(
                  builder: (context, setState) => Column(
                    children: [
                      AccountTypeField(
                        value: accountType,
                        onChanged: (v) => setState(() => accountType = v),
                      ),
                      CardFields(
                        draft: cardDraft,
                        onChanged: () => setState(() {}),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      // Investment type picker: chips + search at bottom.
      await tester.tap(
        find.widgetWithText(SheetSelectField<String>, 'Investment type'),
      );
      await tester.pumpAndSettle();
      final itemTop = tester.getTopLeft(find.text('General investment')).dy;
      final chipsTop = tester
          .getTopLeft(find.byKey(const ValueKey('sheet-select-sections')))
          .dy;
      final searchTop = tester
          .getTopLeft(find.byKey(const ValueKey('sheet-select-search')))
          .dy;
      expect(chipsTop, greaterThan(itemTop));
      expect(searchTop, greaterThan(chipsTop));

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('sheet-select-sections')),
          matching: find.text('Govt & savings'),
        ),
      );
      await tester.pumpAndSettle();
      final sheet = find.byType(BottomSheet);
      expect(
        find.descendant(
          of: sheet,
          matching: find.text('Public Provident Fund (PPF)'),
        ),
        findsOneWidget,
      );
      expect(
        find.descendant(of: sheet, matching: find.text('Mutual fund')),
        findsNothing,
      );
      await tester.tap(
        find.descendant(
          of: sheet,
          matching: find.text('Public Provident Fund (PPF)'),
        ),
      );
      await tester.pumpAndSettle();
      expect(accountType, 'ppf');

      // Co-brand picker: search at bottom.
      await tester.ensureVisible(
        find.byKey(const ValueKey('card-cobrand-picker')),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('card-cobrand-picker')));
      await tester.pumpAndSettle();
      final cobrandTop = tester.getTopLeft(find.text('No co-brand')).dy;
      final cobrandSearchTop = tester
          .getTopLeft(find.byKey(const ValueKey('cobrand-picker-search')))
          .dy;
      expect(cobrandSearchTop, greaterThan(cobrandTop));
    },
  );

  testWidgets(
    'showTransactionAccountSheet adds bottom category chips and search for 6+ accounts',
    (tester) async {
      final app = decodeBook(null, 'Fixture');
      addTearDown(app.dispose);
      final logos = BankLogoCache.test(MemoryStore(), (_) async => null);
      const accounts = [
        LedgerAccount(
          id: 'cash',
          name: 'Cash',
          kind: AccountKind.asset,
          ownerId: 'me',
          icon: 'cash',
        ),
        LedgerAccount(
          id: 'hdfc',
          name: 'HDFC Savings',
          kind: AccountKind.asset,
          ownerId: 'me',
          icon: 'bank',
          bankDetails: BankDetails(bankName: 'HDFC Bank'),
        ),
        LedgerAccount(
          id: 'icici',
          name: 'ICICI Coral',
          kind: AccountKind.liability,
          ownerId: 'me',
          icon: 'card',
        ),
        LedgerAccount(
          id: 'mf',
          name: 'Nifty 50 Index',
          kind: AccountKind.asset,
          ownerId: 'me',
          icon: 'invest',
        ),
        LedgerAccount(
          id: 'fd',
          name: 'SBI FD',
          kind: AccountKind.asset,
          ownerId: 'me',
          icon: 'fd',
        ),
        LedgerAccount(
          id: 'loan',
          name: 'Home Loan',
          kind: AccountKind.liability,
          ownerId: 'me',
          icon: 'loan',
        ),
      ];
      String? picked;
      await tester.pumpWidget(
        ProviderScope(
          overrides: [bankLogoSourceProvider.overrideWithValue(logos)],
          child: BookScope(
            controller: app,
            child: MaterialApp(
              theme: buildTheme(),
              home: Scaffold(
                body: Builder(
                  builder: (context) => TextButton(
                    onPressed: () async =>
                        picked = await showTransactionAccountSheet(
                          context,
                          accounts: accounts,
                          title: 'Account',
                        ),
                    child: const Text('open'),
                  ),
                ),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();

      final listTop = tester.getTopLeft(find.text('Cash')).dy;
      final chipsTop = tester
          .getTopLeft(
            find.byKey(const ValueKey('transaction-account-sections')),
          )
          .dy;
      final searchTop = tester
          .getTopLeft(find.byKey(const ValueKey('transaction-account-search')))
          .dy;
      expect(chipsTop, greaterThan(listTop));
      expect(searchTop, greaterThan(chipsTop));

      await tester.tap(
        find.descendant(
          of: find.byKey(const ValueKey('transaction-account-sections')),
          matching: find.text('Cards'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('HDFC Savings'), findsNothing);
      await tester.tap(find.text('ICICI Coral'));
      await tester.pumpAndSettle();
      expect(picked, 'icici');
    },
  );
}
