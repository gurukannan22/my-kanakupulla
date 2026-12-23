import 'dart:async';

import 'app_controller.dart';

/// An opened personal book and the operations supported by its storage adapter.
class OpenBook {
  const OpenBook({
    required this.controller,
    required this.save,
    required this.close,
  });

  final AppController controller;
  final Future<void> Function(AppController) save;
  final Future<void> Function() close;
}

enum BookSessionStatus { loading, ready, openFailed, saveFailed }

/// Orders saves and closes across identity changes. The next book waits for
/// outstanding writes before opening, including when the same user signs back in.
class BookSession {
  BookSession({required this.open, required this.onStatusChanged});

  static Future<void> _pending = Future.value();

  final Future<OpenBook> Function() open;
  final void Function() onStatusChanged;
  OpenBook? _book;
  AppController? get controller => _book?.controller;
  BookSessionStatus _status = BookSessionStatus.loading;
  BookSessionStatus get status => _status;
  bool _disposed = false;
  bool _opening = false;
  bool _saveQueued = false;
  bool _saveRequested = false;
  int _lastSavedRevision = -1;

  void _setStatus(BookSessionStatus status) {
    if (_disposed || _status == status) return;
    _status = status;
    onStatusChanged();
  }

  Future<void> load() {
    if (_disposed || _opening || _book != null) return Future.value();
    _opening = true;
    _setStatus(BookSessionStatus.loading);
    final opening = _pending.then((_) => _load());
    _pending = opening;
    return opening;
  }

  Future<void> _load() async {
    try {
      if (_disposed) return;
      final loaded = await open();
      if (_disposed) {
        loaded.controller.dispose();
        await loaded.close();
        return;
      }
      _book = loaded;
      _lastSavedRevision = loaded.controller.durableRevision;
      loaded.controller.addListener(save);
      _setStatus(BookSessionStatus.ready);
      // Only now, because a restored cloud copy must reach [save].
      final backup = loaded.controller.cloudBackup;
      if (backup != null) unawaited(backup.resume());
    } catch (_) {
      _setStatus(BookSessionStatus.openFailed);
    } finally {
      _opening = false;
    }
  }

  void save() {
    final book = _book;
    if (_disposed ||
        book == null ||
        book.controller.durableRevision == _lastSavedRevision) {
      return;
    }
    _saveRequested = true;
    if (_saveQueued) return;
    _saveQueued = true;
    _pending = _pending.then((_) async {
      try {
        do {
          _saveRequested = false;
          final revision = book.controller.durableRevision;
          if (revision == _lastSavedRevision) continue;
          try {
            await book.save(book.controller);
          } catch (_) {
            // A newer edit may have queued while this write was in flight.
            // Save that snapshot before closing; without a newer revision,
            // surface the failure rather than retrying indefinitely.
            if (_saveRequested && book.controller.durableRevision > revision) {
              continue;
            }
            rethrow;
          }
          _lastSavedRevision = revision;
        } while (_saveRequested);
        _setStatus(BookSessionStatus.ready);
      } catch (_) {
        _setStatus(BookSessionStatus.saveFailed);
      } finally {
        _saveQueued = false;
      }
    });
  }

  void dispose() {
    _disposed = true;
    final book = _book;
    if (book == null) return;
    book.controller.removeListener(save);
    book.controller.dispose();
    _pending = _pending.then((_) async {
      try {
        await book.close();
      } catch (_) {
        // A close failure must not block the next session's reads.
      }
    });
  }
}
