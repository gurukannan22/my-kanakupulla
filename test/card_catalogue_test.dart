import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/card_catalogue.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:finance_app/ui/common/card_catalogue_picker.dart';
import 'package:finance_app/ui/common/card_fields.dart';
import 'package:finance_app/ui/finance_app/finance_app.dart';
import 'package:finance_app/ui/screens/account_detail/account_detail_screen.dart';
import 'package:finance_app/ui/screens/accounts/accounts_screen.dart';
import 'package:finance_app/ui/screens/add_account/add_account_screen.dart';
import 'package:finance_app/ui/common/book_scope.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_fonts/google_fonts.dart';

const migration =
    'supabase/migrations/20261215120000_credit_card_catalogue.sql';

String sql(String value) => "'${value.replaceAll("'", "''")}'";

void main() {
  setUpAll(() => GoogleFonts.config.allowRuntimeFetching = false);

  final bundled = CardCatalogue.parse(
    File(cardCatalogueAsset).readAsStringSync(),
  );

  test('the bundled list names app banks and https artwork', () {
    final banks = indianBanks.values.expand((group) => group).toSet();
    expect(bundled.cards, hasLength(51));
    for (final card in bundled.cards) {
      expect(banks, contains(card.bank), reason: card.name);
      expect(card.artworkUrl, startsWith('https://'), reason: card.name);
    }
    final amazon = bundled.named('amazon pay icici bank credit card')!;
    expect(amazon.bank, 'ICICI Bank');
    expect(
      amazon.artworkUrl,
      startsWith('https://www.icici.bank.in/content/dam/icicibank/'),
    );
    expect(
      bundled.cards.where((c) => c.artworkUrl!.contains('twimg')),
      isEmpty,
    );
  });

  test('the database migration seeds every bundled card', () {
    final seed = File(migration).readAsStringSync();
    for (final card in bundled.cards) {
      expect(
        seed,
        contains(
          '(${sql(card.bank)}, ${sql(card.name)}, ${sql(card.artworkUrl!)})',
        ),
        reason: card.name,
      );
      expect(seed, contains("(${sql(card.bank)}, "), reason: card.bank);
    }
    expect(seed, contains('enable row level security'));
    expect(seed, isNot(contains('twimg')));
  });

  test('parsing skips incomplete rows and non-https artwork', () {
    final catalogue = CardCatalogue.parse('''
      {"cards": [
        {"bank": "HDFC Bank", "name": "Regalia", "artwork": "http://x/a.png"},
        {"bank": "", "name": "No bank"},
        {"name": "Missing bank"},
        {"bank": "Axis Bank", "name": "Magnus", "artwork": "https://x/m.webp"}
      ]}
    ''');
    expect(catalogue.cards.map((c) => c.name), ['Regalia', 'Magnus']);
    expect(catalogue.cards.first.artworkUrl, isNull);
    expect(CardCatalogue.parse('[]').cards, isEmpty);
  });

  test('search matches every word and keeps only the chosen bank', () {
    final sbi = bundled.search('', bank: 'State Bank of India');
    expect(sbi, isNotEmpty);
    expect(sbi.map((c) => c.bank).toSet(), {'State Bank of India'});
    expect(
      sbi.map((c) => c.name),
      containsAll(['SimplySAVE SBI Card', 'Tata Neu Infinity SBI Card']),
    );
    expect(bundled.search('tata neu', bank: 'HDFC Bank').map((c) => c.name), [
      'Tata Neu Plus HDFC Bank Credit Card',
    ]);
    expect(bundled.search('regalia', bank: 'State Bank of India'), isEmpty);
    expect(bundled.search('', bank: 'Federal Bank'), isEmpty);
    expect(bundled.search('amazon icici').map((c) => c.name), [
      'Amazon Pay ICICI Bank Credit Card',
    ]);
    expect(bundled.search('').length, bundled.cards.length);
    expect(bundled.search('', bank: ' ').length, bundled.cards.length);
  });

  test('a chosen card sets the provider bank, co-brand, and catalogueCard', () {
    final draft = CardDetailsDraft()
      ..applyCatalogueCard(bundled.named('Amazon Pay ICICI Bank Credit Card')!);
    expect(draft.providerBank, 'ICICI Bank');
    expect(draft.customProviderBank, isFalse);
    expect(draft.coBrand, 'Amazon Pay');
    expect(draft.catalogueCard, 'Amazon Pay ICICI Bank Credit Card');
    final built = draft.build();
    expect(built.catalogueCard, 'Amazon Pay ICICI Bank Credit Card');
    final roundTrip = CardDetails.fromJson(built.toJson());
    expect(roundTrip?.catalogueCard, 'Amazon Pay ICICI Bank Credit Card');
  });

  test('match resolves renamed cards and avoids ambiguous/wrong cards', () {
    expect(
      bundled.match(name: 'Amazon Pay', bank: 'ICICI Bank')?.name,
      'Amazon Pay ICICI Bank Credit Card',
    );
    expect(
      bundled.match(name: 'HDFC Millennia', bank: 'HDFC Bank')?.name,
      'Millennia Credit Card',
    );
    expect(
      bundled.match(name: 'Regalia', bank: 'HDFC Bank')?.name,
      'Regalia Credit Card',
    );
    expect(
      bundled
          .match(
            name: 'My Shopping Card',
            bank: 'HDFC Bank',
            catalogueCard: 'Swiggy HDFC Bank Credit Card',
          )
          ?.name,
      'Swiggy HDFC Bank Credit Card',
    );
    expect(
      bundled.match(name: 'Coral RuPay', bank: 'ICICI Bank')?.name,
      'ICICI Bank Coral RuPay Credit Card',
    );
    expect(
      bundled.match(name: 'ICICI Coral RuPay', bank: 'ICICI Bank')?.name,
      'ICICI Bank Coral RuPay Credit Card',
    );
    expect(bundled.match(name: 'Coral', bank: 'ICICI Bank'), isNull);
    // A card saved without its bank, or with a short bank name, still finds
    // its face through the name or co-brand.
    expect(
      bundled.match(name: 'Amazon Pay', coBrand: 'Amazon Pay')?.name,
      'Amazon Pay ICICI Bank Credit Card',
    );
    expect(
      bundled
          .match(name: 'Shopping', bank: 'ICICI', coBrand: 'Amazon Pay')
          ?.name,
      'Amazon Pay ICICI Bank Credit Card',
    );
    expect(bundled.match(name: 'Platinum'), isNull);
  });

  testWidgets('matching cards show CardArtwork in Home, Accounts, and Detail', (
    tester,
  ) async {
    kUseGoogleFonts = false;
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(412, 915);
    addTearDown(tester.view.reset);

    final app = decodeBook(null, 'Fixture');
    addTearDown(app.dispose);
    app.addAccount(
      const LedgerAccount(
        id: 'card-apay',
        name: 'Amazon Pay',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'card',
        openingPaise: -250000,
        cardDetails: CardDetails(
          providerBank: 'ICICI Bank',
          coBrand: 'Amazon Pay',
          catalogueCard: 'Amazon Pay ICICI Bank Credit Card',
        ),
      ),
    );
    app.addAccount(
      const LedgerAccount(
        id: 'card-coral',
        name: 'Coral RuPay',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'card',
        openingPaise: -120000,
        cardDetails: CardDetails(providerBank: 'ICICI Bank', network: 'RuPay'),
      ),
    );
    app.addAccount(
      const LedgerAccount(
        id: 'card-other',
        name: 'My Everyday Card',
        kind: AccountKind.liability,
        ownerId: 'me',
        icon: 'card',
        openingPaise: -50000,
        cardDetails: CardDetails(providerBank: 'HDFC Bank'),
      ),
    );

    await tester.pumpWidget(FinanceApp(controller: app));
    await tester.pumpAndSettle();
    expect(find.byType(CardArtwork), findsNWidgets(2));

    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(theme: buildTheme(), home: const AccountsScreen()),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CardArtwork), findsNWidgets(2));

    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: const AccountDetailScreen(
            accountId: 'card-apay',
            workspaceId: 'me',
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(CardArtwork), findsOneWidget);

    await tester.pumpWidget(
      BookScope(
        controller: app,
        child: MaterialApp(
          theme: buildTheme(),
          home: const AddAccountScreen(initialType: 'card'),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byType(TextFormField).first,
      'Amazon Pay ICICI Bank Credit Card',
    );
    await tester.pumpAndSettle();
    expect(find.byType(CardArtwork), findsOneWidget);
  });

  testWidgets('the picker lists only the chosen bank cards', (tester) async {
    CatalogueCard? picked;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cardCatalogueProvider.overrideWith(
            (ref) async => const CardCatalogue([
              CatalogueCard(bank: 'Axis Bank', name: 'Magnus Credit Card'),
              CatalogueCard(bank: 'HDFC Bank', name: 'Regalia Credit Card'),
            ]),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => picked = await showCardCataloguePicker(
                context,
                bank: 'HDFC Bank',
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Regalia Credit Card'), findsOneWidget);
    expect(find.text('Magnus Credit Card'), findsNothing);
    await tester.tap(find.text('Regalia Credit Card'));
    await tester.pumpAndSettle();
    expect(picked?.bank, 'HDFC Bank');
  });

  testWidgets('the picker says when the chosen bank has no listed cards', (
    tester,
  ) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          cardCatalogueProvider.overrideWith(
            (ref) async => const CardCatalogue([
              CatalogueCard(bank: 'Axis Bank', name: 'Magnus Credit Card'),
            ]),
          ),
        ],
        child: MaterialApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () =>
                  showCardCataloguePicker(context, bank: 'Federal Bank'),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    expect(find.text('Magnus Credit Card'), findsNothing);
    expect(
      find.text('No Federal Bank cards listed yet. Type its name instead.'),
      findsOneWidget,
    );
  });

  testWidgets(
    'CardArtwork rotates portrait card faces into landscape orientation',
    (tester) async {
      late MemoryImage portraitProvider;
      late MemoryImage landscapeProvider;
      await tester.runAsync(() async {
        Future<MemoryImage> encodeBox(int w, int h) async {
          final recorder = ui.PictureRecorder();
          Canvas(recorder).drawRect(
            Rect.fromLTWH(0, 0, w.toDouble(), h.toDouble()),
            Paint()..color = const Color(0xFF332266),
          );
          final pic = recorder.endRecording();
          final img = await pic.toImage(w, h);
          final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!
              .buffer
              .asUint8List();
          img.dispose();
          pic.dispose();
          return MemoryImage(Uint8List.fromList(bytes));
        }

        portraitProvider = await encodeBox(30, 50);
        landscapeProvider = await encodeBox(50, 30);
      });

      const sbiNeu = CatalogueCard(
        bank: 'State Bank of India',
        name: 'Tata Neu Infinity SBI Card',
        artworkUrl: 'https://example.com/portrait.png',
      );
      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: CardArtwork(
                  sbiNeu,
                  width: 60,
                  imageProvider: portraitProvider,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          portraitProvider,
          tester.element(find.byType(CardArtwork)),
        ),
      );
      await tester.pump();

      final rotated = find.byType(RotatedBox);
      expect(rotated, findsOneWidget);
      expect(tester.widget<RotatedBox>(rotated).quarterTurns, 3);
      final portraitSize = tester.getSize(find.byType(CardArtwork));
      expect(portraitSize.width, closeTo(60, 0.1));
      expect(portraitSize.height, closeTo(60 * .63, 0.1));

      await tester.pumpWidget(
        ProviderScope(
          child: MaterialApp(
            home: Scaffold(
              body: Center(
                child: CardArtwork(
                  sbiNeu,
                  width: 60,
                  imageProvider: landscapeProvider,
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => precacheImage(
          landscapeProvider,
          tester.element(find.byType(CardArtwork)),
        ),
      );
      await tester.pump();

      expect(find.byType(RotatedBox), findsNothing);
      final landscapeSize = tester.getSize(find.byType(CardArtwork));
      expect(landscapeSize.width, closeTo(60, 0.1));
      expect(landscapeSize.height, closeTo(60 * .63, 0.1));
    },
  );

  testWidgets('CardArtwork trims transparent padding before sizing the face', (
    tester,
  ) async {
    late MemoryImage padded;
    await tester.runAsync(() async {
      final recorder = ui.PictureRecorder();
      // A portrait card in a wide transparent canvas, like ICICI's images.
      Canvas(recorder).drawRect(
        const Rect.fromLTWH(30, 5, 40, 64),
        Paint()..color = const Color(0xFF332266),
      );
      final pic = recorder.endRecording();
      final img = await pic.toImage(100, 74);
      final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!
          .buffer
          .asUint8List();
      img.dispose();
      pic.dispose();
      padded = MemoryImage(Uint8List.fromList(bytes));
    });

    const card = CatalogueCard(
      bank: 'ICICI Bank',
      name: 'ICICI Bank HPCL Super Saver',
      artworkUrl: 'https://example.com/padded.webp',
    );
    await tester.pumpWidget(
      ProviderScope(
        child: MaterialApp(
          home: Scaffold(
            body: Center(
              child: CardArtwork(card, width: 60, imageProvider: padded),
            ),
          ),
        ),
      ),
    );
    await tester.runAsync(() async {
      await precacheImage(padded, tester.element(find.byType(CardArtwork)));
      await Future<void>.delayed(const Duration(milliseconds: 50));
    });
    await tester.pump();

    // The canvas is landscape, but the card inside it is portrait.
    expect(find.byType(RotatedBox), findsOneWidget);
    final size = tester.getSize(find.byType(CardArtwork));
    expect(size.width, closeTo(60, 0.1));
    expect(size.height, closeTo(60 * .63, 0.1));
  });
}
