import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:finance_app/data/bank_logo_cache.dart';
import 'package:finance_app/data/bank_logo_sources.dart';
import 'package:finance_app/domain/bank_details.dart';
import 'package:finance_app/ui/common/bank_logo.dart';
import 'package:finance_app/ui/common/app_services.dart';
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
  test('catalog covers exactly the banks with upstream symbols', () {
    final banks = indianBanks.values.expand((group) => group);
    final unsupported = {
      'NSDL Payments Bank',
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
    expect(bankLogoMonogramOnly, everyElement(isIn(bankLogoCodes.keys)));
    for (final slug in bankLogoMonogramOnly) {
      expect(BankLogoCache.urlFor(slug), isNull, reason: slug);
    }
    expect(BankLogoCache.maxBytes, 150 * 1024);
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
      ...indianBanks.values
          .expand((group) => group)
          .where((bank) => bankLogoMonogramOnly.contains(bankSlug(bank))),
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
}

Widget logoApp(BankLogoCache source, String bank) => ProviderScope(
  overrides: [bankLogoSourceProvider.overrideWithValue(source)],
  child: MaterialApp(home: Center(child: BankLogo(bank))),
);
