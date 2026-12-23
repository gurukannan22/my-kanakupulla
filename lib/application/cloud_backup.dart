import 'dart:async';

import 'app_controller.dart';

/// The signed-in owner's copy of the book in the cloud.
abstract interface class CloudCopy {
  /// Makes the cloud match the phone. Returns false when it already did.
  /// Throws when the cloud could not be updated.
  Future<bool> push();

  /// Reads the cloud copy without touching the phone. Null means the cloud
  /// was reached and holds nothing.
  Future<Object?> fetch();

  /// Replaces the phone's book with a copy from [fetch].
  Future<void> restore(Object copy);
}

/// What the cloud still needs, kept across restarts.
enum BackupTodo { none, push, restore }

/// Remembers the backup state on the device.
abstract interface class BackupMemory {
  Future<BackupTodo> readTodo();
  Future<void> writeTodo(BackupTodo todo);
  Future<DateTime?> readSavedAt();
  Future<void> writeSavedAt(DateTime at);
}

enum BackupStatus {
  /// Nothing has been sent or checked yet.
  idle,

  /// Looking for an existing cloud copy.
  checking,

  saving,
  saved,

  /// The last upload did not arrive. It is tried again later.
  saveFailed,

  /// The cloud copy could not be read, so nothing is uploaded.
  restoreFailed,

  /// The phone and the cloud both hold records. The owner picks one.
  choose,
}

/// Keeps the cloud copy safe and up to date.
///
/// An upload replaces the whole cloud copy, so nothing is uploaded until an
/// unfinished restore is settled. Uploads run one at a time and a failed one
/// is remembered.
class CloudBackup {
  CloudBackup({
    required this.copy,
    required this.memory,
    required this.book,
    DateTime Function()? now,
  }) : _now = now ?? DateTime.now;

  final CloudCopy copy;
  final BackupMemory memory;
  final AppController book;
  final DateTime Function() _now;

  final _listeners = <void Function()>{};
  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  BackupStatus _status = BackupStatus.idle;
  BackupStatus get status => _status;
  DateTime? _savedAt;
  DateTime? get savedAt => _savedAt;

  bool get busy =>
      _status == BackupStatus.checking || _status == BackupStatus.saving;

  bool _restorePending = false;
  bool _busy = false;
  bool _pushAgain = false;
  bool _disposed = false;

  /// The book revision that holds the restored copy. The restore is settled
  /// only once the phone has saved it.
  int? _restoredRevision;

  void _set(BackupStatus status) {
    _status = status;
    if (_disposed) return;
    for (final listener in _listeners.toList()) {
      listener();
    }
  }

  /// Finds the cloud copy for a phone with no saved book, before the first
  /// local save. Throws only when the unfinished restore cannot be noted,
  /// because opening then would put the cloud copy at risk.
  Future<void> restoreNewPhone() async {
    try {
      final found = await copy.fetch();
      if (found != null) {
        await copy.restore(found);
        _set(BackupStatus.saved);
      }
    } catch (_) {
      await memory.writeTodo(BackupTodo.restore);
      _restorePending = true;
      _set(BackupStatus.restoreFailed);
    }
  }

  /// Picks up work an earlier session left behind.
  Future<void> resume() async {
    if (_busy || _status == BackupStatus.choose) return;
    // A restored copy is only waiting for the phone to save it.
    if (_restoredRevision != null) return;
    if (_restorePending) return _check();
    if (_status == BackupStatus.saveFailed) return _push();
  }

  /// Reads what an earlier session left. Must finish before the first save.
  Future<void> load() async {
    BackupTodo todo;
    try {
      _savedAt = await memory.readSavedAt();
      todo = await memory.readTodo();
    } catch (_) {
      // Unknown, so look at the cloud before uploading anything.
      todo = BackupTodo.restore;
    }
    // A blank book with nothing waiting to upload may be a restore that an
    // older version of the app lost track of.
    if (todo == BackupTodo.restore ||
        (todo == BackupTodo.none && book.personalBookUntouched)) {
      _restorePending = true;
    } else if (todo == BackupTodo.push) {
      _set(BackupStatus.saveFailed);
    }
  }

  /// Call after the phone has saved [revision] of the book.
  Future<void> bookSaved(int revision) async {
    final restored = _restoredRevision;
    if (restored != null && revision >= restored) {
      _restoredRevision = null;
      _restorePending = false;
      await _note(BackupTodo.none);
      if (!_busy) _set(BackupStatus.saved);
    }
    if (_restorePending) {
      if (restored == null) await resume();
      return;
    }
    await _push();
  }

  /// Tries again after a failure, on the owner's request.
  Future<void> retry() => resume();

  /// Replaces the phone's records with the cloud copy.
  Future<void> useCloudCopy() async {
    if (_restorePending && !_busy) await _check(useCloud: true);
  }

  /// Keeps the phone's records and replaces the cloud copy.
  Future<void> usePhoneCopy() async {
    if (!_restorePending || _busy) return;
    _restorePending = false;
    await _push();
  }

  Future<void> _check({bool useCloud = false}) async {
    if (_busy) return;
    _busy = true;
    _set(BackupStatus.checking);
    var empty = false;
    try {
      final found = await copy.fetch();
      if (_disposed) return;
      if (found == null) {
        empty = true;
      } else if (useCloud || book.personalBookUntouched) {
        // Restoring notifies the book's listeners, which saves the phone.
        // [bookSaved] then settles the restore.
        final before = book.durableRevision;
        _restoredRevision = before + 1;
        await copy.restore(found);
      } else {
        _set(BackupStatus.choose);
      }
    } catch (_) {
      _restoredRevision = null;
      _set(BackupStatus.restoreFailed);
    } finally {
      _busy = false;
    }
    if (_disposed) return;
    if (empty) {
      _restorePending = false;
      if (book.personalBookUntouched) {
        await _note(BackupTodo.none);
        _set(BackupStatus.idle);
      } else {
        await _push();
      }
    } else if (!_restorePending) {
      // The phone saved the restored book while this check was finishing.
      await _push();
    }
  }

  Future<void> _push() async {
    if (_busy) {
      _pushAgain = true;
      return;
    }
    _busy = true;
    _set(BackupStatus.saving);
    // Noted first, so an upload cut short by a closed app is tried again.
    await _note(BackupTodo.push);
    var failed = false;
    var sent = false;
    do {
      _pushAgain = false;
      try {
        sent = await copy.push() || sent;
        failed = false;
      } catch (_) {
        failed = true;
      }
    } while (_pushAgain && !_disposed);
    if (!failed) {
      await _note(BackupTodo.none);
      if (sent || _savedAt == null) {
        _savedAt = _now();
        try {
          await memory.writeSavedAt(_savedAt!);
        } catch (_) {
          // The time is only shown to the owner.
        }
      }
    }
    _busy = false;
    if (_pushAgain && !_disposed) return _push();
    _set(failed ? BackupStatus.saveFailed : BackupStatus.saved);
  }

  Future<void> _note(BackupTodo todo) async {
    try {
      await memory.writeTodo(todo);
    } catch (_) {
      // The upload itself still runs. Only the reminder is lost.
    }
  }

  void dispose() {
    _disposed = true;
    _listeners.clear();
  }
}
