import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import '../application/device_services.dart';
import 'bank_logo_sources.dart';

/// SVG logos fetched on demand from jsDelivr and stored as BLOBs in a small
/// device database shared across app sessions.
class BankLogoCache implements BankLogoSource {
  BankLogoCache() : _store = SqliteLogoStore(), _fetch = _download;

  @visibleForTesting
  BankLogoCache.test(this._store, this._fetch);

  /// Largest logo accepted; real ones are a few kilobytes.
  static const maxBytes = 150 * 1024;

  /// How long to wait before asking again for a bank that had no logo.
  static const retryMissingAfter = Duration(days: 7);

  static String? urlFor(String slug) {
    if (slug.startsWith(coBrandLogoPrefix)) {
      return coBrandLogoUrls[slug.substring(coBrandLogoPrefix.length)];
    }
    if (slug.startsWith(paymentNetworkLogoPrefix)) {
      return paymentNetworkLogoUrls[slug.substring(
        paymentNetworkLogoPrefix.length,
      )];
    }
    if (slug.startsWith(serviceLogoPrefix) || slug.startsWith(linkLogoPrefix)) {
      return trackedLogoUrl(slug);
    }
    if (slug == tamilNaduGramaBankSlug) return tamilNaduGramaBankLogo;
    if (bankLogoUrls[slug] case final url?) return url;
    if (financeProviderLogoUrl(slug) case final url?) return url;
    final code = bankLogoCodes[slug];
    if (code == null || bankLogoUnusableSymbols.contains(slug)) return null;
    return 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351'
        '/assets/logos/$code/symbol.svg';
  }

  @override
  bool hasLogo(String slug) => urlFor(slug) != null;

  final LogoStore _store;
  final Future<Uint8List?> Function(String slug) _fetch;
  final _memory = <String, (Uint8List?, DateTime)>{};
  final _pending = <String, Future<Uint8List?>>{};

  /// Bytes already in memory, to draw without a frame of monogram.
  @override
  Uint8List? peek(String slug) => _memory[slug]?.$1;

  @override
  Future<Uint8List?> load(String slug) {
    if (!hasLogo(slug)) return Future.value();
    final cached = _memory[slug];
    if (cached != null && _isFresh(cached)) return Future.value(cached.$1);
    return _pending[slug] ??= _load(slug).whenComplete(() {
      _pending.remove(slug);
    });
  }

  bool _isFresh((Uint8List?, DateTime) cached) =>
      cached.$1 != null ||
      DateTime.now().difference(cached.$2) < retryMissingAfter;

  Future<Uint8List?> _load(String slug) async {
    final storeKey = logoStoreKey(slug);
    (Uint8List?, DateTime)? cached;
    try {
      cached = await _store.read(storeKey);
    } catch (_) {
      // The cache may be unavailable on a fresh installation.
    }
    if (cached != null && _isFresh(cached)) {
      _memory[slug] = cached;
      return cached.$1;
    }

    final isService = slug.startsWith(serviceLogoPrefix);
    if (isService) _fetchAllServices();

    final Uint8List? bytes;
    try {
      bytes = await (isService ? _inTurn(slug) : _fetch(slug));
    } catch (_) {
      return null; // Retry transient failures next time.
    }

    final checked = DateTime.now();
    _memory[slug] = (bytes, checked);
    try {
      await _store.write(storeKey, bytes, checked);
    } catch (_) {
      // Keep the in-memory copy when SQLite cannot save it.
    }
    return bytes;
  }

  bool _servicesAsked = false;

  /// Asks for every service logo as soon as one is missing, so the requests
  /// never show which services the owner uses.
  void _fetchAllServices() {
    if (_servicesAsked) return;
    _servicesAsked = true;
    for (final slug in serviceLogoSlugs) {
      unawaited(load(slug));
    }
  }

  static const _servicesAtOnce = 4;
  final _waiting = <Completer<void>>[];
  int _running = 0;

  /// Runs a few service downloads at a time.
  Future<Uint8List?> _inTurn(String slug) async {
    if (_running >= _servicesAtOnce) {
      final turn = Completer<void>();
      _waiting.add(turn);
      await turn.future;
    } else {
      _running++;
    }
    try {
      return await _fetch(slug);
    } finally {
      if (_waiting.isEmpty) {
        _running--;
      } else {
        _waiting.removeAt(0).complete();
      }
    }
  }

  /// SVG symbols plus the raster icons in [bankLogoUrls].
  static const logoContentTypes = {
    'image/svg+xml',
    'image/png',
    'image/jpeg',
    'image/webp',
  };

  /// Null when the logo is missing or unusable. Network failures are retryable.
  static Future<Uint8List?> _download(String slug) async {
    final url = urlFor(slug);
    if (url == null) return null;
    final isBankBanner = slug == tamilNaduGramaBankSlug;
    // The official SVG embeds its full header as a raster image.
    final downloadLimit = isBankBanner ? 1536 * 1024 : maxBytes;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      if (response.statusCode == 429 || response.statusCode >= 500) {
        throw HttpException('Logo source temporarily unavailable');
      }
      final type = response.headers.contentType?.mimeType;
      if (response.statusCode != 200 ||
          !logoContentTypes.contains(type) ||
          response.contentLength > downloadLimit) {
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
        if (builder.length > downloadLimit) return null;
      }
      if (builder.isEmpty) return null;
      final bytes = builder.takeBytes();
      return isBankBanner ? await extractGramaBankEmblem(bytes) : bytes;
    } finally {
      client.close(force: true);
    }
  }
}

/// The bank's header has a square emblem area at (12, 6) in its 300×68 SVG.
@visibleForTesting
Future<Uint8List?> extractGramaBankEmblem(Uint8List bytes) async {
  final svg = utf8.decode(bytes);
  final raster = RegExp(r'data:image/jpeg;base64,([A-Za-z0-9+/=]+)')
      .firstMatch(svg)
      ?.group(1);
  final expectedHeader = RegExp(r'''viewBox\s*=\s*["']0 0 300 68["']''');
  if (raster == null || !expectedHeader.hasMatch(svg)) return null;

  final codec = await ui.instantiateImageCodec(
    base64Decode(raster),
    targetWidth: 900,
  );
  try {
    final image = (await codec.getNextFrame()).image;
    try {
      final recorder = ui.PictureRecorder();
      ui.Canvas(recorder).drawImageRect(
        image,
        ui.Rect.fromLTWH(
          image.width * .04,
          image.height * 6 / 68,
          image.width * .16,
          image.height * 48 / 68,
        ),
        const ui.Rect.fromLTWH(0, 0, 96, 96),
        ui.Paint()..filterQuality = ui.FilterQuality.high,
      );
      final picture = recorder.endRecording();
      try {
        final emblem = await picture.toImage(96, 96);
        try {
          final png = await emblem.toByteData(format: ui.ImageByteFormat.png);
          return png?.buffer.asUint8List();
        } finally {
          emblem.dispose();
        }
      } finally {
        picture.dispose();
      }
    } finally {
      image.dispose();
    }
  } finally {
    codec.dispose();
  }
}

/// Where logo bytes live on the device; null bytes record "no logo".
abstract interface class LogoStore {
  Future<(Uint8List?, DateTime)?> read(String slug);
  Future<void> write(String slug, Uint8List? bytes, DateTime checkedAt);
}

class SqliteLogoStore implements LogoStore {
  late final Future<Database> _db = _open();

  static Future<Database> _open() async => openDatabase(
    p.join(await getDatabasesPath(), 'bank_logos.db'),
    version: 2,
    onUpgrade: (db, oldVersion, _) async {
      // Version 1 stored PNGs and misses from the old source.
      if (oldVersion < 2) await db.delete('logos');
    },
    onCreate: (db, _) => db.execute(
      'CREATE TABLE logos (slug TEXT PRIMARY KEY, bytes BLOB, '
      'checked_at INTEGER NOT NULL)',
    ),
  );

  @override
  Future<(Uint8List?, DateTime)?> read(String slug) async {
    final rows = await (await _db).query(
      'logos',
      where: 'slug = ?',
      whereArgs: [slug],
    );
    if (rows.isEmpty) return null;
    return (
      rows.first['bytes'] as Uint8List?,
      DateTime.fromMillisecondsSinceEpoch(rows.first['checked_at'] as int),
    );
  }

  @override
  Future<void> write(String slug, Uint8List? bytes, DateTime checkedAt) async {
    await (await _db).insert('logos', {
      'slug': slug,
      'bytes': bytes,
      'checked_at': checkedAt.millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.replace);
  }
}
