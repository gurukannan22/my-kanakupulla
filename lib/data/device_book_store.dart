import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/app_controller.dart';
import '../application/book_session.dart';
import '../application/cloud_backup.dart';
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
  });

  final Future<LocalDatabase> Function(String owner) openDb;
  final FlutterSecureStorage storage;
  final SupabaseClient? cloudClient;

  /// Replaces the hosted copy in tests.
  final CloudCopy Function(AppController book)? cloudCopy;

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

      CloudBackup? backupFor(AppController app) {
        if (owner == 'offline') return null;
        final client = cloudClient;
        final copy =
            cloudCopy?.call(app) ??
            (client == null
                ? null
                : SupabaseDbService(owner, app, client: client));
        if (copy == null) return null;
        return app.cloudBackup = CloudBackup(
          copy: copy,
          memory: _BackupNotes(storage, key),
          book: app,
        );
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
          final backup = backupFor(book);
          await backup?.restoreNewPhone();
          await db.saveBook(book);
          return _openedDatabase(db, book, backup);
        }
      }
      final backup = backupFor(book);
      await backup?.load();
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

/// Backup state kept beside the book on this device.
class _BackupNotes implements BackupMemory {
  const _BackupNotes(this.storage, this.key);

  final FlutterSecureStorage storage;
  final String key;

  @override
  Future<BackupTodo> readTodo() async {
    final name = await storage.read(key: '$key.cloudTodo');
    return BackupTodo.values.asNameMap()[name] ?? BackupTodo.none;
  }

  @override
  Future<void> writeTodo(BackupTodo todo) =>
      storage.write(key: '$key.cloudTodo', value: todo.name);

  @override
  Future<DateTime?> readSavedAt() async =>
      DateTime.tryParse(await storage.read(key: '$key.cloudSavedAt') ?? '');

  @override
  Future<void> writeSavedAt(DateTime at) =>
      storage.write(key: '$key.cloudSavedAt', value: at.toIso8601String());

  /// Joined by commas. An unmarked copy is kept as an empty part.
  @override
  Future<List<String>> readMarks() async =>
      (await storage.read(key: '$key.cloudMarks'))?.split(',') ?? const [];

  @override
  Future<void> writeMarks(List<String> marks) => marks.isEmpty
      ? storage.delete(key: '$key.cloudMarks')
      : storage.write(key: '$key.cloudMarks', value: marks.join(','));
}
