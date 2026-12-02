import 'dart:async';
import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../app_state.dart';
import 'backup.dart';
import 'local_book.dart';

/// Three-way comparison: last synchronized contents, current device, and server revision.
/// Concurrent changes require the user to choose a copy; never silently overwrite them.
enum SyncAction { upload, download, conflict, current }

SyncAction syncAction({
  required bool localChanged,
  required bool remoteChanged,
}) {
  if (localChanged && remoteChanged) return SyncAction.conflict;
  if (remoteChanged) return SyncAction.download;
  return localChanged ? SyncAction.upload : SyncAction.current;
}

class PersonalSync extends ChangeNotifier {
  PersonalSync(this.owner, this.book);
  final String owner;
  final AppController book;
  final _storage = const FlutterSecureStorage();
  String get _key => 'kanakupulla.sync.$owner';
  String? _pass, revision, fingerprint;
  String status = 'Off';
  bool busy = false, closed = false, conflict = false;
  String? observedConflictRevision;
  Timer? timer;
  bool get enabled => _pass != null;
  SupabaseClient get db => Supabase.instance.client;
  bool get active => !closed && db.auth.currentUser?.id == owner;
  Future<void> start() async {
    if (!active) return;
    try {
      final raw = await _storage.read(key: _key);
      if (!active || raw == null) return;
      final config = jsonDecode(raw);
      _pass = config['pass'];
      revision = config['revision'];
      fingerprint = config['fingerprint'];
      schedule();
      await sync();
    } catch (_) {
      if (active) {
        status = 'Sync settings could not be opened';
        notifyListeners();
      }
    }
  }

  void schedule() {
    timer?.cancel();
    timer = Timer.periodic(const Duration(seconds: 45), (_) {
      if (WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed) {
        unawaited(sync());
      }
    });
  }

  Future<void> persist() => _storage.write(
    key: _key,
    value: jsonEncode({
      'pass': _pass,
      'revision': revision,
      'fingerprint': fingerprint,
    }),
  );
  Future<void> enable(String pass) async {
    if (!active || busy) return;
    _pass = pass;
    revision = null;
    fingerprint = null;
    await persist();
    schedule();
    await sync();
  }

  Future<void> disable() async {
    if (busy) return;
    timer?.cancel();
    final previous = _pass;
    _pass = null;
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      _pass = previous;
      schedule();
      rethrow;
    }
    _pass = null;
    revision = null;
    fingerprint = null;
    conflict = false;
    status = 'Off';
    if (!closed) notifyListeners();
  }

  Future<void> deleteRemote() async {
    if (!active || enabled) return;
    await db.from('personal_sync').delete().eq('owner_id', owner);
  }

  String contents() {
    final j = jsonDecode(encodeBook(book)) as Map<String, dynamic>;
    j.remove('lock');
    return jsonEncode(j);
  }

  Future<String> digest(String value) async =>
      base64.encode((await Sha256().hash(utf8.encode(value))).bytes);
  Future<void> sync({SyncAction? choice}) async {
    if (busy || !enabled || !active) return;
    busy = true;
    notifyListeners();
    try {
      final local = contents(), hash = await digest(local);
      final row = await db
          .from('personal_sync')
          .select('revision')
          .eq('owner_id', owner)
          .maybeSingle();
      if (!active) return;
      final remote = row?['revision'] as String?;
      var action = syncAction(
        localChanged: hash != fingerprint,
        remoteChanged: remote != revision,
      );
      if ((action == SyncAction.conflict ||
              (remote == null && action == SyncAction.download)) &&
          choice != null &&
          remote == observedConflictRevision) {
        action = choice;
      }
      if (action == SyncAction.conflict ||
          (action == SyncAction.download && row == null)) {
        conflict = true;
        observedConflictRevision = remote;
        status = 'Copies differ. Choose which to keep.';
        return;
      }
      if (action == SyncAction.upload) {
        final encrypted = await compute(sealBackup, (local, _pass!));
        if (!active) return;
        final result = await db.rpc(
          'save_personal_sync',
          params: {'p_expected': remote, 'p_ciphertext': encrypted},
        );
        if (result == null) {
          status = 'Newer changes found. Sync again.';
          return;
        }
        revision = result as String;
        fingerprint = hash;
      } else if (action == SyncAction.download) {
        if (row == null) {
          conflict = false;
          status = 'No cloud copy available';
          return;
        }
        final data = await db
            .from('personal_sync')
            .select('ciphertext')
            .eq('owner_id', owner)
            .eq('revision', remote!)
            .maybeSingle();
        if (data == null) {
          status = 'Cloud copy changed. Sync again.';
          return;
        }
        final raw = await compute(openBackup, (
          data['ciphertext'] as String,
          _pass!,
        ));
        if (!active || contents() != local) {
          status = 'Local edits pending';
          return;
        }
        book.restorePersonal(decodeBook(raw, book.profileName));
        revision = remote;
        fingerprint = await digest(contents());
      }
      if (!active) return;
      await persist();
      conflict = false;
      status = 'Up to date';
    } on SecretBoxAuthenticationError {
      status = 'Incorrect sync passphrase.';
    } on FormatException {
      status = 'Cloud copy format is unsupported.';
    } catch (_) {
      status = 'Sync paused. Check the connection and passphrase.';
    } finally {
      busy = false;
      if (!closed) notifyListeners();
    }
  }

  @override
  void dispose() {
    closed = true;
    timer?.cancel();
    super.dispose();
  }
}

class SyncScope extends InheritedNotifier<PersonalSync> {
  const SyncScope({
    super.key,
    required PersonalSync service,
    required super.child,
  }) : super(notifier: service);
  static PersonalSync? of(BuildContext c) =>
      c.dependOnInheritedWidgetOfExactType<SyncScope>()?.notifier;
}
