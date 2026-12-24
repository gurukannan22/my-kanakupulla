import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/app_controller.dart';
import '../application/book_session.dart';
import '../application/cloud_backup.dart';
import '../application/earlier_copies.dart';
import 'device_copies.dart';
import 'exact_book.dart';
import 'local_book.dart';
import 'local_db.dart';
import 'supabase_db.dart';

/// Loads the SQLite personal book, upgrading legacy secure storage when needed.
class DeviceBookStore {
  const DeviceBookStore({
    this.openDb = LocalDatabase.open,
    this.storage = const FlutterSecureStorage(),
    this.cloudClient,
    this.cloudCopy,
    this.deviceName,
    this.onSignedOut,
  });

  final Future<LocalDatabase> Function(String owner) openDb;
  final FlutterSecureStorage storage;
  final SupabaseClient? cloudClient;

  /// Replaces the hosted copy in tests.
  final CloudCopy Function(AppController book)? cloudCopy;

  /// Signs this phone out after another device asked for it.
  final Future<void> Function()? onSignedOut;

  /// Names this phone in the list of signed-in devices.
  final Future<String> Function()? deviceName;

  Future<OpenBook> open({required String owner, required String name}) async {
    final key = 'kanakupulla.private.v1.$owner';
    LocalDatabase? db;
    try {
      db = await openDb(owner);
    } catch (_) {
      // Secure storage remains available when SQLite cannot be opened.
    }
    if (db == null) return _openSecureBook(key, name);
    try {
      final result = await db.loadBookWithStatus(name);
      try {
        await db.purgeCaptureTexts(DateTime.now());
      } catch (_) {
        // Raw payment text is purged again on the next open.
      }
      var book = result.app;
      final notes = db;

      Future<CloudBackup?> backupFor(AppController app) async {
        final copies = DeviceCopies(notes, app);
        app.earlierCopies = copies;
        if (owner == 'offline') return null;
        final client = cloudClient;
        final copy =
            cloudCopy?.call(app) ??
            (client == null
                ? null
                : SupabaseDbService(
                    owner,
                    app,
                    client: client,
                    deviceName: await _deviceName(),
                  ));
        if (copy == null) return null;
        return app.cloudBackup = CloudBackup(
          copy: copy,
          memory: _SyncNotes(notes, copies, storage, key),
          book: app,
        )..onSignedOut = onSignedOut;
      }

      if (result.wasEmpty) {
        final legacy = await storage.read(key: key);
        final auto = await storage.read(key: '$key.autoSms');
        if (legacy != null) {
          book.dispose();
          book = decodeBook(legacy, name)..autoSms = auto == 'yes';
          await db.saveBook(book);
          await storage.delete(key: key);
          await storage.delete(key: '$key.autoSms');
        } else {
          final backup = await backupFor(book);
          await backup?.restoreNewPhone();
          await db.saveBook(book);
          await backup?.load();
          return _openedDatabase(db, book, backup);
        }
      }
      final backup = await backupFor(book);
      await backup?.load();
      try {
        await DeviceCopies(db, book).keep(exactBook(book), CopyReason.daily);
      } catch (_) {
        // The book itself is safe. Tomorrow's copy tries again.
      }
      return _openedDatabase(db, book, backup);
    } catch (_) {
      try {
        await db.close();
      } catch (_) {
        // Preserve the original opening error.
      }
      rethrow;
    }
  }

  Future<String> _deviceName() async {
    try {
      final name = (await deviceName?.call())?.trim() ?? '';
      if (name.isNotEmpty) return name;
    } catch (_) {
      // The list still shows when this phone was last used.
    }
    return 'Phone';
  }

  OpenBook _openedDatabase(
    LocalDatabase db,
    AppController book,
    CloudBackup? backup,
  ) => OpenBook(
    controller: book,
    save: (app) async {
      final revision = app.durableRevision;
      await db.saveBook(app);
      await _saveCaptureTexts(db, app);
      if (backup != null) unawaited(backup.bookSaved(revision));
    },
    close: () async {
      backup?.dispose();
      await db.close();
    },
  );

  /// Keeps raw payment text on the device once its capture is saved. A text
  /// that cannot be written is dropped: the capture itself is already safe.
  Future<void> _saveCaptureTexts(LocalDatabase db, AppController app) async {
    final texts = app.pendingCaptureTexts;
    if (texts.isEmpty) return;
    for (final t in texts) {
      try {
        await db.saveCaptureText(
          captureId: t.captureId,
          source: t.message.source.name,
          sender: t.message.sender,
          text: t.message.text,
          receivedAt: t.message.receivedAt,
        );
      } catch (_) {
        // Raw text is optional; the inbox falls back to parsed fields.
      }
    }
    app.clearCaptureTexts(texts.length);
  }

  Future<OpenBook> _openSecureBook(String key, String name) async {
    final raw = await storage.read(key: key);
    final auto = await storage.read(key: '$key.autoSms');
    final book = decodeBook(raw, name)..autoSms = auto == 'yes';
    var lastSavedBook = encodeBook(book);
    var lastSavedAutoSms = book.autoSms;
    return OpenBook(
      controller: book,
      save: (app) async {
        // Without SQLite there is no device-only store for raw text.
        app.clearCaptureTexts(app.pendingCaptureTexts.length);
        final encoded = encodeBook(app);
        final autoSms = app.autoSms;
        if (encoded == lastSavedBook && autoSms == lastSavedAutoSms) return;
        await storage.write(key: key, value: encoded);
        await storage.write(key: '$key.autoSms', value: autoSms ? 'yes' : 'no');
        lastSavedBook = encoded;
        lastSavedAutoSms = autoSms;
      },
      close: () async {},
    );
  }
}

/// Sync notes kept beside the book on this device.
class _SyncNotes implements BackupMemory {
  const _SyncNotes(this.db, this.copies, this.storage, this.key);

  final LocalDatabase db;
  final DeviceCopies copies;
  final FlutterSecureStorage storage;
  final String key;

  @override
  Future<String> installId() => db.installId();

  @override
  Future<List<SyncPoint>> readPoints() async => [
    for (final p in await db.syncPoints())
      SyncPoint(
        mark: p.mark,
        seen: (jsonDecode(p.seen) as Map).cast<String, int>(),
        book: p.book,
      ),
  ];

  @override
  Future<void> addPoint(SyncPoint point, {String keep = ''}) => db.addSyncPoint(
    mark: point.mark,
    seen: jsonEncode(point.seen),
    book: point.book,
    keep: keep,
  );

  @override
  Future<DateTime?> readSavedAt() async =>
      DateTime.tryParse(await storage.read(key: '$key.cloudSavedAt') ?? '');

  @override
  Future<void> writeSavedAt(DateTime at) =>
      storage.write(key: '$key.cloudSavedAt', value: at.toIso8601String());

  @override
  Future<void> keepCopy(
    String book,
    CopyReason reason, {
    required bool important,
  }) => copies.keep(book, reason, important: important);
}
