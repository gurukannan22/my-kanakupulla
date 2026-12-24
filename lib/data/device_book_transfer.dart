import 'dart:convert';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../application/app_controller.dart';
import '../application/book_transfer.dart';
import '../application/cloud_backup.dart';
import '../application/earlier_copies.dart';
import '../domain/payment_capture.dart';
import '../domain/payment_capture_rules.dart';
import 'backup.dart';
import 'cloud_wire.dart' show exactVersion;
import 'device_copies.dart';
import 'exact_book.dart';

const _format = 'kanakupulla-book';

/// Adds whole books to the open one, and writes it to a backup file.
class DeviceBookTransfer implements BookTransfer {
  DeviceBookTransfer(this._book, this._copies, this._storage);

  /// Set once the records kept without an account are in an account's own
  /// database. The old book itself is never deleted.
  static const _addedKey = 'kanakupulla.before_sign_in.added';
  static const _leftOutKey = 'kanakupulla.before_sign_in.left_out';

  final AppController _book;
  final DeviceCopies _copies;
  final FlutterSecureStorage _storage;

  /// The revision whose save makes the added records safe.
  int? _addedAt;
  OtherBook? _before;
  bool _leftOut = false;

  @override
  OtherBook? get beforeSignIn => _before;
  @override
  bool get leftOut => _leftOut;

  /// Looks for records kept without an account. [open] reads that book, or
  /// returns null when this phone has none.
  Future<void> findBeforeSignIn(Future<AppController?> Function() open) async {
    try {
      final old = await readBeforeSignIn(open, _storage);
      if (old == null) return;
      try {
        final text = exactBook(old);
        final captures = old.captureQueue;
        final rules = old.payeeRules.values.toList();
        _leftOut = await _storage.read(key: _leftOutKey) != null;
        _before = _other(old, () async {
          final before = _before;
          _before = null;
          try {
            await _add(text, fillCash: true);
          } catch (_) {
            _before = before;
            rethrow;
          }
          _addCaptures(captures.captures, captures.appLinkedAccounts, rules);
          _addedAt = _book.durableRevision;
        });
      } finally {
        old.dispose();
      }
    } catch (_) {
      // The old book stays as it is and is looked for at the next opening.
    }
  }

  /// The book kept without an account while its records are in no account yet.
  /// Nothing writes to that book any more, so an empty one is not read again.
  static Future<AppController?> readBeforeSignIn(
    Future<AppController?> Function() open,
    FlutterSecureStorage storage,
  ) async {
    if (await storage.read(key: _addedKey) != null) return null;
    final old = await open();
    if (old == null || !old.personalBookUntouched) return old;
    old.dispose();
    await storage.write(key: _addedKey, value: 'empty');
    return null;
  }

  /// The open book was written to the phone up to [revision].
  Future<void> bookSaved(int revision) async {
    final added = _addedAt;
    if (added == null || revision < added) return;
    try {
      await _storage.write(key: _addedKey, value: 'yes');
      _addedAt = null;
    } catch (_) {
      // Tried again at the next save. Adding twice repeats nothing.
    }
  }

  @override
  Future<void> leaveOut() async {
    await _storage.write(key: _leftOutKey, value: 'yes');
    _leftOut = true;
    _book.transferChanged();
  }

  @override
  Future<String> backupFile({String password = ''}) async {
    final text = jsonEncode({
      'format': _format,
      'v': exactVersion,
      'data': jsonDecode(exactBook(_book)),
    });
    return password.isEmpty ? text : compute(sealBackup, (text, password));
  }

  @override
  Future<OtherBook> openFile(String text, {String password = ''}) async {
    var json = _decode(text);
    if (json['data'] is String && json['salt'] is String) {
      if (password.isEmpty) throw const BackupLocked();
      try {
        json = _decode(await compute(openBackup, (text, password)));
      } on SecretBoxAuthenticationError {
        throw const BackupLocked(wrong: true);
      }
    }
    final version = json['v'];
    if (json['format'] != _format || version is! int || json['data'] is! Map) {
      throw const FormatException('Not a backup file');
    }
    if (version > exactVersion) throw const NewerCloudCopy();
    final AppController opened;
    try {
      opened = bookFromExact(jsonEncode(json['data']), _book.profileName);
    } catch (_) {
      throw const FormatException('Damaged backup file');
    }
    try {
      final book = exactBook(opened);
      return _other(opened, () => _add(book));
    } finally {
      opened.dispose();
    }
  }

  static Map<String, dynamic> _decode(String text) {
    final Object? json;
    try {
      json = jsonDecode(text);
    } catch (_) {
      throw const FormatException('Not a backup file');
    }
    if (json is Map<String, dynamic>) return json;
    throw const FormatException('Not a backup file');
  }

  static OtherBook _other(AppController book, Future<void> Function() add) =>
      OtherBook(
        accounts: book.ledger
            .accountsFor('me')
            .where((a) => a.isFinancialAccount)
            .length,
        records: book.ledger.transactionsFor('me').length,
        add: add,
      );

  Future<void> _add(String theirs, {bool fillCash = false}) async {
    if (!_book.personalBookUntouched) {
      await _copies.keep(exactBook(_book), CopyReason.added, important: true);
    }
    // No waiting from here on, so an edit made meanwhile is never lost.
    showExactBook(
      _book,
      _book.personalBookUntouched
          ? theirs
          : mergeExactBooks(
              mine: fillCash
                  ? _withCashFrom(theirs, exactBook(_book))
                  : exactBook(_book),
              theirs: theirs,
              base: null,
              profileName: _book.profileName,
            ).book,
    );
  }

  /// Every book starts with Cash at zero. A figure entered in the old book is
  /// used while [mine] still has that zero.
  static String _withCashFrom(String theirs, String mine) {
    Map<String, dynamic>? cash(Map<String, dynamic> json) =>
        ((json['book'] as Map)['accounts'] as List? ?? const [])
            .cast<Map<String, dynamic>>()
            .where((a) => a['id'] == 'cash')
            .firstOrNull;
    final json = jsonDecode(mine) as Map<String, dynamic>;
    final here = cash(json);
    final there = cash(jsonDecode(theirs) as Map<String, dynamic>);
    if (here == null || there == null || here['opening'] != 0) return mine;
    here['opening'] = there['opening'];
    return jsonEncode(json);
  }

  /// Found payments and payee rules never travel in a book's text.
  void _addCaptures(
    Iterable<PaymentCapture> captures,
    Map<String, String> linked,
    Iterable<PayeeRule> rules,
  ) {
    final queue = _book.captureQueue;
    final ids = {for (final c in queue.captures) c.id};
    _book.loadCaptures(
      captures: [
        ...queue.captures,
        for (final c in captures)
          if (!ids.contains(c.id)) c,
      ],
      appLinkedAccounts: {...linked, ...queue.appLinkedAccounts},
      rules: {for (final r in rules) r.payeeKey: r, ..._book.payeeRules}.values,
    );
  }
}
