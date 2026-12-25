import 'dart:async';
import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/app_controller.dart';
import '../application/book_session.dart';
import '../application/cloud_backup.dart';
import '../application/earlier_copies.dart';
import 'device_book_transfer.dart';
import 'device_copies.dart';
import 'local_book.dart';
import 'local_db.dart';
import 'platform_device_services.dart' show DeviceDetails;
import 'supabase_db.dart';

/// Names the book from before signing in was required.
const _withoutAccount = 'offline';

/// Loads the SQLite personal book, upgrading legacy secure storage when needed.
class DeviceBookStore {
  const DeviceBookStore({
    this.openDb = LocalDatabase.open,
    this.openWithoutAccount = LocalDatabase.openWithoutAccount,
    this.storage = const FlutterSecureStorage(),
    this.cloudClient,
    this.cloudCopy,
    this.deviceDetails,
    this.onSignedOut,
  });

  final Future<LocalDatabase> Function(String owner) openDb;

  /// Opens the book from before signing in was required, if there is one.
  final Future<LocalDatabase?> Function() openWithoutAccount;
  final FlutterSecureStorage storage;
  final SupabaseClient? cloudClient;

  /// Replaces the hosted copy in tests.
  final CloudCopy Function(AppController book)? cloudCopy;

  /// Signs this phone out after another device asked for it.
  final Future<void> Function()? onSignedOut;

  /// Names this phone in the list of signed-in devices.
  final Future<DeviceDetails> Function(String owner)? deviceDetails;

  Future<OpenBook> open({required String owner, required String name}) async {
    final key = 'kanakupulla.private.v1.$owner';
    // Asked for now, so the answer is here by the time the book is read.
    final device = cloudClient == null ? null : _deviceDetails(owner);
    LocalDatabase? db;
    try {
      db = await openDb(owner);
    } catch (_) {
      // Secure storage remains available when SQLite cannot be opened. Without
      // a book there, an empty one would hide the owner's records and never
      // reach the cloud, so the owner is asked to try again.
      if (owner != _withoutAccount && await storage.read(key: key) == null) {
        rethrow;
      }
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

      DeviceBookTransfer? transfer;
      Future<CloudBackup?> backupFor(AppController app) async {
        final copies = DeviceCopies(notes, app);
        app.earlierCopies = copies;
        final moves = transfer = DeviceBookTransfer(app, copies, storage);
        app.transfer = moves;
        if (owner == _withoutAccount) return null;
        final client = cloudClient;
        final copy =
            cloudCopy?.call(app) ??
            (client == null
                ? null
                : SupabaseDbService(
                    owner,
                    app,
                    client: client,
                    device: await device!,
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
          await _loadBalanceChecks(book, key);
          await db.saveBook(book);
          await storage.delete(key: key);
          await storage.delete(key: '$key.autoSms');
          await storage.delete(key: '$key.balanceChecks');
        } else {
          final backup = await backupFor(book);
          await backup?.restoreNewPhone();
          await db.saveBook(book);
          await backup?.load();
          await _findBeforeSignIn(owner, transfer);
          return _openedDatabase(db, book, backup, transfer);
        }
      }
      final backup = await backupFor(book);
      await backup?.load();
      try {
        await DeviceCopies(db, book).keepToday();
      } catch (_) {
        // The book itself is safe. Tomorrow's copy tries again.
      }
      await _findBeforeSignIn(owner, transfer);
      return _openedDatabase(db, book, backup, transfer);
    } catch (_) {
      try {
        await db.close();
      } catch (_) {
        // Preserve the original opening error.
      }
      rethrow;
    }
  }

  /// Whether this phone holds records that are in no account yet.
  Future<bool> hasRecordsWithoutAccount() async {
    try {
      final old = await DeviceBookTransfer.readBeforeSignIn(
        _readWithoutAccount,
        storage,
      );
      old?.dispose();
      return old != null;
    } catch (_) {
      return false;
    }
  }

  Future<void> _findBeforeSignIn(
    String owner,
    DeviceBookTransfer? transfer,
  ) async {
    if (owner == _withoutAccount) return;
    await transfer?.findBeforeSignIn(_readWithoutAccount);
  }

  /// Reads the book kept without an account. It is only ever read.
  Future<AppController?> _readWithoutAccount() async {
    final db = await openWithoutAccount();
    if (db != null) {
      try {
        final result = await db.loadBookWithStatus('there');
        if (!result.wasEmpty) return result.app;
        result.app.dispose();
      } finally {
        await db.close();
      }
    }
    final legacy = await storage.read(
      key: 'kanakupulla.private.v1.$_withoutAccount',
    );
    return legacy == null ? null : decodeBook(legacy, 'there');
  }

  Future<DeviceDetails> _deviceDetails(String owner) async {
    try {
      if (await deviceDetails?.call(owner) case final found?) return found;
    } catch (_) {
      // The list still shows when this phone was last used.
    }
    return (name: 'Phone', system: '', app: '', phone: null);
  }

  OpenBook _openedDatabase(
    LocalDatabase db,
    AppController book,
    CloudBackup? backup,
    DeviceBookTransfer? transfer,
  ) => OpenBook(
    controller: book,
    save: (app) async {
      final revision = app.durableRevision;
      await db.saveBook(app);
      await transfer?.bookSaved(revision);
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

  Future<void> _loadBalanceChecks(AppController book, String key) async {
    final checks = await storage.read(key: '$key.balanceChecks');
    if (checks == null) return;
    try {
      book.loadDeviceBalanceChecks(jsonDecode(checks));
    } on FormatException {
      // A balance check is optional device data.
    }
  }

  Future<OpenBook> _openSecureBook(String key, String name) async {
    final raw = await storage.read(key: key);
    final auto = await storage.read(key: '$key.autoSms');
    final book = decodeBook(raw, name)..autoSms = auto == 'yes';
    await _loadBalanceChecks(book, key);
    var lastSavedChecks = jsonEncode(book.deviceBalanceChecks);
    var lastSavedBook = encodeBook(book);
    var lastSavedAutoSms = book.autoSms;
    return OpenBook(
      controller: book,
      save: (app) async {
        // Without SQLite there is no device-only store for raw text.
        app.clearCaptureTexts(app.pendingCaptureTexts.length);
        final encoded = encodeBook(app);
        final autoSms = app.autoSms;
        if (encoded != lastSavedBook || autoSms != lastSavedAutoSms) {
          await storage.write(key: key, value: encoded);
          await storage.write(
            key: '$key.autoSms',
            value: autoSms ? 'yes' : 'no',
          );
          lastSavedBook = encoded;
          lastSavedAutoSms = autoSms;
        }
        final checks = jsonEncode(app.deviceBalanceChecks);
        if (checks != lastSavedChecks) {
          await storage.write(key: '$key.balanceChecks', value: checks);
          lastSavedChecks = checks;
        }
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
