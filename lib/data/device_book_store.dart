import 'dart:async';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../application/app_controller.dart';
import '../application/book_session.dart';
import 'local_book.dart';
import 'local_db.dart';
import 'supabase_db.dart';

/// Loads the SQLite personal book, upgrading legacy secure storage when needed.
class DeviceBookStore {
  const DeviceBookStore({
    this.openDb = LocalDatabase.open,
    this.storage = const FlutterSecureStorage(),
    this.cloudClient,
  });

  final Future<LocalDatabase> Function(String owner) openDb;
  final FlutterSecureStorage storage;
  final SupabaseClient? cloudClient;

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
      var book = result.app;

      SupabaseDbService? cloudFor(AppController app) =>
          cloudClient != null && owner != 'offline'
          ? SupabaseDbService(owner, app, client: cloudClient)
          : null;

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
          final cloud = cloudFor(book);
          if (cloud != null && cloud.active) {
            try {
              await cloud.pullBook();
            } catch (_) {
              // A network failure leaves the initial local book available.
            }
          }
          await db.saveBook(book);
          return _openedDatabase(db, book, cloud);
        }
      }
      return _openedDatabase(db, book, cloudFor(book));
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
    SupabaseDbService? cloud,
  ) => OpenBook(
    controller: book,
    save: (app) async {
      await db.saveBook(app);
      if (cloud != null && cloud.active) {
        unawaited(cloud.pushBook().catchError((_) => false));
      }
    },
    close: db.close,
  );

  Future<OpenBook> _openSecureBook(String key, String name) async {
    final raw = await storage.read(key: key);
    final auto = await storage.read(key: '$key.autoSms');
    final book = decodeBook(raw, name)..autoSms = auto == 'yes';
    var lastSavedBook = encodeBook(book);
    var lastSavedAutoSms = book.autoSms;
    return OpenBook(
      controller: book,
      save: (app) async {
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
