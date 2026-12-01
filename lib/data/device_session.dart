import 'dart:async';

import 'package:local_auth/local_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../app_state.dart';
import 'local_book.dart';
import 'local_db.dart';
import 'sms_review.dart';
import 'supabase_db.dart';

/// Serialize saves across session changes so a returning user loads the latest write.
class DeviceSession extends StatefulWidget {
  const DeviceSession({
    super.key,
    required this.owner,
    required this.name,
    required this.builder,
    this.enableSync = true,
    this.openDb,
  });
  final String owner, name;
  final bool enableSync;
  final Future<LocalDatabase> Function(String owner)? openDb;
  final Widget Function(AppController) builder;
  @override
  State<DeviceSession> createState() => _DeviceSessionState();
}

class _DeviceSessionState extends State<DeviceSession>
    with WidgetsBindingObserver {
  bool locked = false, authenticating = false;
  String? lockError;
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !locked) {
      book?.recordDueBills(DateTime.now());
      unawaited(scanIfEnabled());
    }
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.inactive ||
            state == AppLifecycleState.hidden) &&
        book?.lockEnabled == true &&
        !authenticating) {
      setState(() => locked = true);
    }
  }

  Future<void> unlock() async {
    if (authenticating) return;
    authenticating = true;
    lockError = null;
    try {
      final ok = await LocalAuthentication().authenticate(
        localizedReason: "Open your private book",
      );
      if (mounted && ok) {
        setState(() {
          locked = false;
          lockError = null;
        });
        book?.recordDueBills(DateTime.now());
        unawaited(scanIfEnabled());
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => lockError = 'Device unlock unavailable. Check screen lock.',
        );
      }
    } finally {
      authenticating = false;
    }
  }

  Future<void> scanIfEnabled() async {
    final current = book;
    if (locked || current == null || !current.autoSms) return;
    try {
      final lines = await readSmsCandidates(askPermission: false);
      if (mounted && !locked && current.autoSms) {
        current.setSmsReview(true, lines);
      }
    } catch (_) {
      /* Manual review remains available. */
    }
  }

  static const storage = FlutterSecureStorage();
  static Future<void> pending = Future.value();
  LocalDatabase? localDb;
  SupabaseDbService? cloudDb;
  AppController? book;
  bool failed = false, writeFailed = false;
  bool _saveQueued = false, _saveRequested = false;
  int _lastSavedRevision = -1;
  String? _lastSavedBook;
  bool? _lastSavedAutoSms;
  String get storageKey => 'kanakupulla.private.v1.${widget.owner}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  Future<void> load() async {
    LocalDatabase? db;
    try {
      await pending;
      try {
        final opener = widget.openDb ?? LocalDatabase.open;
        db = await opener(widget.owner);
      } catch (_) {
        // Fallback when sqflite platform channel is not mounted (e.g. unit tests).
      }

      late AppController loaded;
      SupabaseDbService? cloud;
      if (db != null) {
        final result = await db.loadBookWithStatus(widget.name);
        loaded = result.app;
        if (widget.enableSync && widget.owner != 'offline') {
          cloud = SupabaseDbService(widget.owner, loaded);
        }
        if (result.wasEmpty) {
          // One-time migration of legacy pre-SQLite records, then store in DB only.
          final legacy = await storage.read(key: storageKey);
          final auto = await storage.read(key: '$storageKey.autoSms');
          if (legacy != null) {
            loaded = decodeBook(legacy, widget.name);
            loaded.autoSms = auto == 'yes';
            if (widget.enableSync && widget.owner != 'offline') {
              cloud = SupabaseDbService(widget.owner, loaded);
            }
            await db.saveBook(loaded);
            await storage.delete(key: storageKey);
            await storage.delete(key: '$storageKey.autoSms');
          } else {
            if (cloud != null && cloud.active) {
              try {
                await cloud.pullBook();
              } catch (_) {
                // Offline or backend unavailable: fall back to initial local DB book.
              }
            }
            // Persist the pulled cloud book or initial local book so SQLite holds all data.
            await db.saveBook(loaded);
          }
        }
      } else {
        final data = await storage.read(key: storageKey);
        final auto = await storage.read(key: '$storageKey.autoSms');
        loaded = decodeBook(data, widget.name);
        loaded.autoSms = auto == 'yes';
        _lastSavedBook = encodeBook(loaded);
        _lastSavedAutoSms = loaded.autoSms;
      }

      if (!mounted) {
        await db?.close();
        return;
      }
      _lastSavedRevision = loaded.durableRevision;
      localDb = db;
      cloudDb = cloud;
      book = loaded..addListener(save);
      locked = book!.lockEnabled;
      if (!locked) {
        unawaited(scanIfEnabled());
        book!.recordDueBills(DateTime.now());
      }
      setState(() => failed = false);
    } catch (_) {
      if (db != null && !identical(db, localDb)) {
        try {
          await db.close();
        } catch (_) {
          // Surface the opening error rather than a cleanup error.
        }
      }
      if (mounted) setState(() => failed = true);
    }
  }

  void save() {
    final current = book;
    if (current == null || current.durableRevision == _lastSavedRevision) {
      return;
    }
    _saveRequested = true;
    if (_saveQueued) return;
    _saveQueued = true;
    final db = localDb, key = storageKey, cloud = cloudDb;
    pending = pending.then((_) async {
      try {
        do {
          _saveRequested = false;
          final targetRevision = current.durableRevision;
          if (targetRevision == _lastSavedRevision) continue;
          if (db != null) {
            await db.saveBook(current);
            _lastSavedRevision = targetRevision;
            if (cloud != null && cloud.active) {
              unawaited(cloud.pushBook().catchError((_) => false));
            }
          } else {
            final raw = encodeBook(current), auto = current.autoSms;
            if (raw != _lastSavedBook || auto != _lastSavedAutoSms) {
              await storage.write(key: key, value: raw);
              await storage.write(
                key: '$key.autoSms',
                value: auto ? 'yes' : 'no',
              );
              _lastSavedBook = raw;
              _lastSavedAutoSms = auto;
            }
            _lastSavedRevision = targetRevision;
          }
        } while (_saveRequested);
        if (mounted && writeFailed) setState(() => writeFailed = false);
      } catch (_) {
        if (mounted) setState(() => writeFailed = true);
      } finally {
        _saveQueued = false;
      }
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    book?.removeListener(save);
    book?.dispose();
    final db = localDb;
    // Sign-out can happen during a write. Close only after queued saves and
    // let the next identity wait on the same queue before opening its book.
    if (db != null) {
      pending = pending.then((_) async {
        try {
          await db.close();
        } catch (_) {
          // A close failure must not block the next session's reads.
        }
      });
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = book;
    if (current == null || writeFailed) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: failed || writeFailed
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        writeFailed
                            ? 'Your latest change could not be saved.'
                            : 'Your private records could not be opened.',
                      ),
                      TextButton(
                        onPressed: writeFailed ? save : load,
                        child: const Text('Retry'),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(),
          ),
        ),
      );
    }
    final child = widget.builder(current);
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        ExcludeSemantics(
          excluding: locked,
          child: ExcludeFocus(
            excluding: locked,
            child: Offstage(offstage: locked, child: child),
          ),
        ),
        if (locked)
          Positioned.fill(
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: Scaffold(
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton(
                        onPressed: unlock,
                        child: const Text('Unlock Kanakupulla'),
                      ),
                      if (lockError != null) ...[
                        const SizedBox(height: 12),
                        Text(lockError!),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
