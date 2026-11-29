import 'dart:async';

import 'package:local_auth/local_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../app_state.dart';
import 'local_book.dart';
import 'local_db.dart';
import 'personal_sync.dart';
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
  });
  final String owner, name;
  final bool enableSync;
  final Widget Function(AppController) builder;
  @override
  State<DeviceSession> createState() => _DeviceSessionState();
}

class _DeviceSessionState extends State<DeviceSession>
    with WidgetsBindingObserver {
  bool locked = false, authenticating = false, syncStarted = false;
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
        if (sync != null && !syncStarted) {
          syncStarted = true;
          unawaited(sync!.start());
        }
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

  Future<void> scanIfEnabled() async{
   final current=book;if(locked||current==null||!current.autoSms)return;
   try{final lines=await readSmsCandidates(askPermission:false);if(mounted&&!locked&&current.autoSms)current.setSmsReview(true,lines);}catch(_){/* Manual review remains available. */}
  }
  static const storage = FlutterSecureStorage();
  static Future<void> pending = Future.value();
  LocalDatabase? localDb;
  SupabaseDbService? remoteDb;
  Timer? _remotePushTimer;
  AppController? book;
  PersonalSync? sync;
  bool failed = false, writeFailed = false;
  String get storageKey => 'kanakupulla.private.v1.${widget.owner}';
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    load();
  }

  Future<void> load() async {
    try {
      await pending;
      LocalDatabase? db;
      try {
        db = await LocalDatabase.open(widget.owner);
      } catch (_) {
        // Fallback when sqflite platform channel is not mounted (e.g. pure unit tests).
      }
      localDb = db;

      AppController loaded;
      if (db != null) {
        if (!await db.hasData()) {
          final legacy = await storage.read(key: storageKey);
          final auto = await storage.read(key: '$storageKey.autoSms');
          if (legacy != null) {
            loaded = decodeBook(legacy, widget.name);
            loaded.autoSms = auto == 'yes';
            await db.saveBook(loaded);
            await storage.delete(key: storageKey);
            await storage.delete(key: '$storageKey.autoSms');
          } else {
            loaded = await db.loadBook(widget.name);
          }
        } else {
          loaded = await db.loadBook(widget.name);
        }
      } else {
        final data = await storage.read(key: storageKey);
        final auto = await storage.read(key: '$storageKey.autoSms');
        loaded = decodeBook(data, widget.name);
        loaded.autoSms = auto == 'yes';
      }

      if (!mounted) {
        await db?.close();
        return;
      }
      book = loaded..addListener(save);
      locked = book!.lockEnabled;
      if (widget.enableSync && widget.owner != 'offline') {
        sync = PersonalSync(widget.owner, book!);
        remoteDb = SupabaseDbService(widget.owner, book!);
        if (!locked) {
          syncStarted = true;
          unawaited(sync!.start());
          unawaited(remoteDb!.pushBook().catchError((_) {}));
        }
      }
      if (!locked) {
        unawaited(scanIfEnabled());
        book!.recordDueBills(DateTime.now());
      }
      setState(() => failed = false);
    } catch (_) {
      if (mounted) setState(() => failed = true);
    }
  }

  void save() {
    final current = book;
    if (current == null) return;
    final db = localDb;
    final raw = db == null ? encodeBook(current) : null;
    final key = storageKey, auto = current.autoSms;
    pending = pending.then((_) async {
      try {
        if (db != null) {
          await db.saveBook(current);
        } else {
          await storage.write(key: key, value: raw!);
          await storage.write(key: '$key.autoSms', value: auto ? 'yes' : 'no');
        }
        if (mounted && writeFailed) setState(() => writeFailed = false);
      } catch (_) {
        if (mounted) setState(() => writeFailed = true);
      }
    });
    if (remoteDb != null && !locked) {
      _remotePushTimer?.cancel();
      _remotePushTimer = Timer(const Duration(seconds: 3), () {
        unawaited(remoteDb?.pushBook().catchError((_) {}));
      });
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _remotePushTimer?.cancel();
    sync?.dispose();
    book?.removeListener(save);
    book?.dispose();
    unawaited(localDb?.close());
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final current = book;
    if (current == null || writeFailed) {
      return MaterialApp(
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
    final child = sync == null
        ? widget.builder(current)
        : SyncScope(service: sync!, child: widget.builder(current));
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
