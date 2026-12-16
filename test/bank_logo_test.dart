import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:finance_app/data/bank_logo_cache.dart';
import 'package:finance_app/data/bank_logo_sources.dart';
import 'package:finance_app/domain/account_credit.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/domain/finance_providers.dart';
import 'package:finance_app/domain/gold_plan_jewellers.dart';
import 'package:finance_app/ui/common/bank_logo.dart';
import 'package:finance_app/ui/common/card_brand.dart';
import 'package:finance_app/ui/common/app_services.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:flutter_test/flutter_test.dart';

class MemoryStore implements LogoStore {
  final rows = <String, (Uint8List?, DateTime)>{};

  @override
  Future<(Uint8List?, DateTime)?> read(String slug) async => rows[slug];

  @override
  Future<void> write(String slug, Uint8List? bytes, DateTime at) async =>
      rows[slug] = (bytes, at);
}

final svgBytes = utf8.encode('''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 20 20">
  <defs>
    <linearGradient id="fill"><stop stop-color="red"/>
      <stop offset="1" stop-color="blue"/></linearGradient>
    <clipPath id="clip"><circle cx="10" cy="10" r="8"/></clipPath>
  </defs>
  <rect width="20" height="20" fill="url(#fill)" clip-path="url(#clip)"/>
</svg>
''');

void main() {
  test('gold platforms and private lenders have site icons', () {
    for (final provider in [...digitalGoldPlatforms, ...privateLenders]) {
      expect(
        BankLogoCache.urlFor(bankSlug(provider.name)),
        providerLogoUrlsByDomain[provider.domain] ??
            siteIconUrl(provider.domain),
        reason: provider.name,
      );
    }
    expect(loanLenders, contains('Cholamandalam Finance'));
    expect(loanLenders.toSet(), hasLength(loanLenders.length));
    expect(
      [for (final lender in goldLoanLenders) lender.name],
      containsAll(['Muthoot Finance', 'Muthoot FinCorp', 'Manappuram Finance']),
    );
    expect(groupProviders(digitalGoldPlatforms).keys.first, 'Gold providers');
  });

  test('every offline gold plan jeweller uses a verified non-favicon logo', () {
    for (final jeweller in goldPlanJewellers) {
      final slug = providerKey(jeweller.name);
      final url = BankLogoCache.urlFor(slug);
      expect(url, isNotNull, reason: jeweller.name);
      expect(url, startsWith('https://'), reason: jeweller.name);
      expect(
        url,
        isNot(contains('google.com/s2/favicons')),
        reason: jeweller.name,
      );
      expect(logoStoreKey(slug), 'hd2:$slug', reason: jeweller.name);
    }
  });

  test('catalog covers exactly the banks with upstream symbols', () {
    final banks = indianBanks.values.expand((group) => group);
    final unsupported = {
      'NSDL Payments Bank',
      'American Express', // Uses its own site icon from bankLogoUrls.
      'SBM Bank India',
      ...indianBanks['Co-operative and rural banks']!,
    };
    expect(banks.map(bankSlug).toSet(), hasLength(banks.length));
    expect(bankLogoCodes, hasLength(54));
    expect(
      bankLogoCodes.keys,
      unorderedEquals(
        banks.where((bank) => !unsupported.contains(bank)).map(bankSlug),
      ),
    );
    expect(bankSlug('Punjab & Sind Bank'), 'punjab-and-sind-bank');
    expect(bankMonogram('State Bank of India'), 'SBI');
    expect(bankMonogram('HDFC Bank'), 'HDFC');
    expect(bankMonogram('Federal Bank'), 'F');
    for (final bank in banks) {
      expect(bankMonogram(bank), isNotEmpty, reason: bank);
    }
  });

  test('logo URLs use pinned SVG symbols and the catalog IFSC prefix', () {
    const base =
        'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351';
    const cases = {
      'state-bank-of-india': 'sbin',
      'punjab-national-bank': 'punb',
      'punjab-and-sind-bank': 'psib',
      'canara-bank': 'cnrb',
      'hdfc-bank': 'hdfc',
      'kotak-mahindra-bank': 'kkbk',
      'icici-bank': 'icic',
    };
    for (final entry in cases.entries) {
      expect(
        BankLogoCache.urlFor(entry.key),
        '$base/assets/logos/${entry.value}/symbol.svg',
      );
    }
    expect(BankLogoCache.urlFor('nsdl-payments-bank'), isNull);
    expect(bankLogoUnusableSymbols, everyElement(isIn(bankLogoCodes.keys)));
    for (final slug in bankLogoUnusableSymbols) {
      expect(BankLogoCache.urlFor(slug), bankLogoUrls[slug], reason: slug);
    }
    expect(BankLogoCache.maxBytes, 150 * 1024);
  });

  test('banks with unusable symbols use square icons from their sites', () {
    for (final MapEntry(key: slug, value: url) in bankLogoUrls.entries) {
      expect(BankLogoCache.urlFor(slug), url, reason: slug);
    }
    for (final bank in [
      'IndusInd Bank',
      'AU Small Finance Bank',
      'HSBC',
      'City Union Bank',
      'American Express',
    ]) {
      expect(bankLogoUrls, contains(bankSlug(bank)), reason: bank);
      expect(
        indianBanks.values.expand((group) => group),
        contains(bank),
        reason: bank,
      );
    }
    expect(
      BankLogoCache.logoContentTypes,
      containsAll(['image/svg+xml', 'image/png', 'image/jpeg']),
    );
  });

  test('raster logos are told apart from SVG by their bytes', () {
    expect(isRasterLogo(const [0x89, 0x50, 0x4e, 0x47, 0x0d]), isTrue);
    expect(isRasterLogo(const [0xff, 0xd8, 0xff, 0xe0]), isTrue);
    expect(isRasterLogo(utf8.encode('GIF89a')), isTrue);
    expect(
      isRasterLogo([
        ...utf8.encode('RIFF'),
        0,
        0,
        0,
        0,
        ...utf8.encode('WEBP'),
      ]),
      isTrue,
    );
    expect(isRasterLogo(svgBytes), isFalse);
    expect(isRasterLogo(const []), isFalse);
  });

  test('the official logo source also matches the Tamilnadu spelling', () {
    for (final bank in ['Tamil Nadu Grama Bank', 'Tamilnadu Grama Bank']) {
      expect(bankSlug(bank), tamilNaduGramaBankSlug);
      expect(BankLogoCache.urlFor(bankSlug(bank)), tamilNaduGramaBankLogo);
    }
  });

  test('crops the raster emblem from the official header format', () async {
    const jpeg =
        '/9j/4AAQSkZJRgABAQAAAQABAAD/2wBDAAgGBgcGBQgHBwcJCQgKDBQNDAsLDBkSEw8UHRofHh0aHBwgJC4nICIsIxwcKDcpLDAxNDQ0Hyc5PTgyPC4zNDL/2wBDAQkJCQwLDBgNDRgyIRwhMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjIyMjL/wAARCAAHAB4DASIAAhEBAxEB/8QAFQABAQAAAAAAAAAAAAAAAAAAAAf/xAAUEAEAAAAAAAAAAAAAAAAAAAAA/8QAFgEBAQEAAAAAAAAAAAAAAAAAAAQG/8QAFBEBAAAAAAAAAAAAAAAAAAAAAP/aAAwDAQACEQMRAD8AhwDcpgAH/9k=';
    final header = utf8.encode(
      '<svg viewBox="0 0 300 68"><image href="data:image/jpeg;base64,$jpeg"/></svg>',
    );
    final bytes = (await extractGramaBankEmblem(header))!;
    expect(bytes.take(4), [0x89, 0x50, 0x4e, 0x47]);
    final codec = await ui.instantiateImageCodec(bytes);
    final image = (await codec.getNextFrame()).image;
    expect((image.width, image.height), (96, 96));
    image.dispose();
    codec.dispose();
  });

  test(
    'an upgraded logo bypasses the old disk entry and downloads once',
    () async {
      final store = MemoryStore()
        ..rows['city-union-bank'] = (Uint8List(1), DateTime.now());
      var requests = 0;
      final cache = BankLogoCache.test(store, (_) async {
        requests++;
        return svgBytes;
      });
      expect(
        await Future.wait([
          cache.load('city-union-bank'),
          cache.load('city-union-bank'),
        ]),
        [svgBytes, svgBytes],
      );
      final reopened = BankLogoCache.test(
        store,
        (_) async => fail('unexpected repeat download'),
      );
      expect(await reopened.load('city-union-bank'), svgBytes);
      expect(requests, 1);
    },
  );

  test('SVGs and misses are read from cache after relaunch', () async {
    final store = MemoryStore();
    var fetches = 0;
    final cache = BankLogoCache.test(store, (slug) async {
      fetches++;
      return slug == 'hdfc-bank' ? svgBytes : null;
    });
    expect(
      await Future.wait([cache.load('hdfc-bank'), cache.load('hdfc-bank')]),
      [svgBytes, svgBytes],
    );
    expect(await cache.load('hdfc-bank'), svgBytes);
    expect(await cache.load('axis-bank'), isNull);
    expect(fetches, 2);
    expect(store.rows['hdfc-bank']?.$1, svgBytes);
    expect(store.rows['axis-bank']?.$1, isNull);
    expect(store.rows.containsKey('axis-bank'), isTrue);

    final relaunch = BankLogoCache.test(store, (_) async {
      fetches++;
      return null;
    });
    expect(await relaunch.load('hdfc-bank'), svgBytes);
    expect(await relaunch.load('axis-bank'), isNull);
    expect(fetches, 2);
  });

  test(
    'misses expire after seven days and offline failures are retryable',
    () async {
      final store = MemoryStore()
        ..rows['canara-bank'] = (
          null,
          DateTime.now().subtract(const Duration(days: 8)),
        );
      var axisAttempts = 0;
      final cache = BankLogoCache.test(store, (slug) async {
        if (slug == 'axis-bank' && axisAttempts++ == 0) {
          throw const SocketException('offline');
        }
        return svgBytes;
      });
      expect(await cache.load('canara-bank'), svgBytes);
      expect(await cache.load('axis-bank'), isNull);
      expect(store.rows.containsKey('axis-bank'), isFalse);
      expect(await cache.load('axis-bank'), svgBytes);
    },
  );

  testWidgets('BankLogo shows a monogram until the SVG arrives', (
    tester,
  ) async {
    final source = BankLogoCache.test(MemoryStore(), (_) async => svgBytes);
    await tester.pumpWidget(logoApp(source, 'HDFC Bank'));
    expect(find.text('HDFC'), findsOneWidget);
    await tester.runAsync(() => SvgBytesLoader(svgBytes).loadBytes(null));
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.text('HDFC'), findsNothing);
    expect(tester.getSize(find.byType(BankLogo)), const Size.square(36));
    final tile = find.descendant(
      of: find.byType(SvgPicture),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is Container &&
            widget.decoration is BoxDecoration &&
            (widget.decoration! as BoxDecoration).color == Colors.white,
      ),
    );
    expect(tile, findsOneWidget);
  });

  test('payment networks map to pinned logo URLs', () {
    expect(paymentNetworkKey('Diners Club'), 'diners');
    expect(paymentNetworkKey('American Express'), 'amex');
    expect(paymentNetworkKey('Mastercard'), 'mastercard');
    expect(paymentNetworkKey('UPI'), 'upi');
    expect(paymentNetworkKey('Unknown'), isNull);
    for (final net in cardNetworks) {
      final url = BankLogoCache.urlFor('network:${paymentNetworkKey(net)}');
      expect(url, isNotNull, reason: net);
      expect(url, isNot(contains('@master')), reason: net);
    }
    expect(BankLogoCache.urlFor('network:visa-alt'), endsWith('visa-alt.svg'));
    expect(BankLogoCache.urlFor('network:upi'), startsWith('https://'));
  });

  testWidgets('a network shows its name until the logo arrives', (
    tester,
  ) async {
    final asked = <String>[];
    final source = BankLogoCache.test(MemoryStore(), (slug) async {
      asked.add(slug);
      return svgBytes;
    });
    await tester.pumpWidget(
      ProviderScope(
        overrides: [bankLogoSourceProvider.overrideWithValue(source)],
        child: const MaterialApp(
          home: Center(child: PaymentNetworkLogo('Mastercard')),
        ),
      ),
    );
    expect(find.text('MC'), findsOneWidget);
    await tester.runAsync(() => SvgBytesLoader(svgBytes).loadBytes(null));
    await tester.pumpAndSettle();
    expect(find.byType(SvgPicture), findsOneWidget);
    expect(find.text('MC'), findsNothing);
    // Dark surfaces use the version on the brand colour.
    expect(asked, [K.light ? 'network:mastercard' : 'network:mastercard-alt']);
    expect(tester.getSize(find.byType(PaymentNetworkLogo)), const Size(30, 20));
  });

  testWidgets('unsupported banks use monograms without fetching', (
    tester,
  ) async {
    final store = MemoryStore();
    var fetches = 0;
    final source = BankLogoCache.test(store, (_) async {
      fetches++;
      return svgBytes;
    });
    for (final bank in [
      'NSDL Payments Bank',
      ...indianBanks['Co-operative and rural banks']!.where(
        (bank) => bankSlug(bank) != tamilNaduGramaBankSlug,
      ),
      'Example Bank',
    ]) {
      await tester.pumpWidget(logoApp(source, bank));
      await tester.pumpAndSettle();
      expect(find.text(bankMonogram(bank)), findsOneWidget, reason: bank);
      expect(find.byType(SvgPicture), findsNothing);
    }
    expect(fetches, 0);
    expect(store.rows, isEmpty);
  });

  test('every known co-brand has an https logo URL in coBrandLogoUrls', () {
    for (final brand in {...knownCoBrands, ...cardCoBrands}) {
      final slug = coBrandSlug(brand);
      final url = BankLogoCache.urlFor(slug);
      expect(url, startsWith('https://'), reason: brand);
    }
    expect(
      BankLogoCache.urlFor(coBrandSlug('Amazon Pay')),
      'https://pbs.twimg.com/profile_images/1214220012979920898/N4tFtfjN_400x400.png',
    );
  });

  testWidgets(
    'CoBrandLogo loads cached raster icon and falls back to monogram',
    (tester) async {
      final png1x1 = base64Decode(
        'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
      );
      final source = BankLogoCache.test(MemoryStore(), (_) async => png1x1);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [bankLogoSourceProvider.overrideWithValue(source)],
          child: const MaterialApp(
            home: Center(child: CoBrandLogo('Amazon Pay')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsOneWidget);
      expect(find.text('pay'), findsNothing);
      expect(source.peek(coBrandSlug('Amazon Pay')), png1x1);

      final offline = BankLogoCache.test(MemoryStore(), (_) async => null);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [bankLogoSourceProvider.overrideWithValue(offline)],
          child: const MaterialApp(
            home: Center(child: CoBrandLogo('Amazon Pay')),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byType(Image), findsNothing);
      expect(find.text('pay'), findsOneWidget);
    },
  );
}

Widget logoApp(BankLogoCache source, String bank) => ProviderScope(
  overrides: [bankLogoSourceProvider.overrideWithValue(source)],
  child: MaterialApp(home: Center(child: BankLogo(bank))),
);
