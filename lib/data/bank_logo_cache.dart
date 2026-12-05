import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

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
    final code = bankLogoCodes[slug];
    if (code == null || bankLogoMonogramOnly.contains(slug)) return null;
    return 'https://cdn.jsdelivr.net/gh/praveenpuglia/indian-banks@3f23351'
        '/assets/logos/$code/symbol.svg';
  }

  final LogoStore _store;
  final Future<Uint8List?> Function(String slug) _fetch;
  final _memory = <String, (Uint8List?, DateTime)>{};
  final _pending = <String, Future<Uint8List?>>{};

  /// Bytes already in memory, to draw without a frame of monogram.
  @override
  Uint8List? peek(String slug) => _memory[slug]?.$1;

  @override
  Future<Uint8List?> load(String slug) {
    if (urlFor(slug) == null) return Future.value();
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
    try {
      final cached = await _store.read(slug);
      if (cached != null && _isFresh(cached)) {
        _memory[slug] = cached;
        return cached.$1;
      }
      final bytes = await _fetch(slug);
      final checked = DateTime.now();
      await _store.write(slug, bytes, checked);
      _memory[slug] = (bytes, checked);
      return bytes;
    } catch (_) {
      return null; // A failed fetch or store operation can be retried.
    }
  }

  /// Null when the SVG is missing or unusable. Network failures are retryable.
  static Future<Uint8List?> _download(String slug) async {
    final url = urlFor(slug);
    if (url == null) return null;
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 8);
    try {
      final request = await client.getUrl(Uri.parse(url));
      final response = await request.close().timeout(
        const Duration(seconds: 15),
      );
      final type = response.headers.contentType?.mimeType;
      if (response.statusCode != 200 ||
          type != 'image/svg+xml' ||
          response.contentLength > maxBytes) {
        return null;
      }
      final builder = BytesBuilder(copy: false);
      await for (final chunk in response) {
        builder.add(chunk);
        if (builder.length > maxBytes) return null;
      }
      return builder.isEmpty ? null : builder.takeBytes();
    } finally {
      client.close(force: true);
    }
  }
}

/// Where SVG bytes live on the device; null bytes record "no logo".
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
