import 'dart:async';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/supabase_db.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

LedgerAccount _account(String id, String name) => LedgerAccount(
  id: id,
  name: name,
  kind: AccountKind.asset,
  ownerId: 'me',
  openingPaise: 100000,
);

/// A cloud that can be unreachable, empty or hold one named account.
class _Cloud implements CloudCopy {
  _Cloud(this.book);

  final AppController book;
  String? saved;
  String mark = '';
  bool offline = false, losesReply = false;
  int pushes = 0, running = 0, mostAtOnce = 0;
  Completer<void>? gate;

  @override
  Future<Object?> fetch() async {
    if (offline) throw StateError('offline');
    return saved;
  }

  @override
  Future<String> readMark() async =>
      offline ? throw StateError('offline') : mark;
  @override
  String markOf(Object copy) => mark;
  @override
  bool onPhone(Object copy) => '$copy'
      .split(',')
      .every(book.ledger.accountsFor('me').map((a) => a.name).contains);

  @override
  Future<bool> push(String mark) async {
    pushes++;
    running++;
    if (running > mostAtOnce) mostAtOnce = running;
    await gate?.future;
    running--;
    if (offline) throw StateError('offline');
    saved = book.ledger.accountsFor('me').map((a) => a.name).join(',');
    this.mark = mark;
    if (losesReply) throw StateError('timed out');
    return true;
  }

  @override
  Future<void> restore(Object copy) async {
    final repo = InMemoryLedger()..addAccount(_account('old', '$copy'));
    final restored = AppController(
      repo: repo,
      profileName: 'Owner',
      local: true,
    );
    book.restorePersonal(restored);
    restored.dispose();
  }
}

class _Memory implements BackupMemory {
  BackupTodo todo = BackupTodo.none;
  DateTime? savedAt;
  bool broken = false;

  @override
  Future<BackupTodo> readTodo() async => todo;
  @override
  Future<void> writeTodo(BackupTodo value) async {
    if (broken) throw StateError('storage');
    todo = value;
  }

  @override
  Future<DateTime?> readSavedAt() async => savedAt;
  @override
  Future<void> writeSavedAt(DateTime at) async => savedAt = at;

  List<String> marks = const [];
  @override
  Future<List<String>> readMarks() async => marks;
  @override
  Future<void> writeMarks(List<String> value) async => marks = value;
}

void main() {
  late AppController book;
  late _Cloud cloud;
  late _Memory memory;
  late CloudBackup backup;

  CloudBackup reopen() => CloudBackup(copy: cloud, memory: memory, book: book);

  setUp(() {
    book = decodeBook(null, 'Owner');
    cloud = _Cloud(book);
    memory = _Memory();
    backup = reopen();
  });
  tearDown(() => book.dispose());

  void addRecords() => book.addAccount(_account('new', 'New'));
  Future<void> save() => backup.bookSaved(book.durableRevision);
  bool has(String name) =>
      book.ledger.accountsFor('me').any((a) => a.name == name);

  test('a new phone gets the cloud copy before its first save', () async {
    cloud.saved = 'Savings';
    await backup.restoreNewPhone();
    expect(has('Savings'), isTrue);
    expect(cloud.pushes, 0);
    expect(memory.todo, BackupTodo.none);
  });

  test('a failed restore never uploads over the cloud copy', () async {
    cloud
      ..saved = 'Savings'
      ..offline = true;
    await backup.restoreNewPhone();
    expect(backup.status, BackupStatus.restoreFailed);
    expect(memory.todo, BackupTodo.restore);

    addRecords();
    await save();
    expect(cloud.pushes, 0);
    expect(cloud.saved, 'Savings');

    // Still held back after the app is closed and opened online.
    cloud.offline = false;
    backup = reopen();
    await backup.load();
    await backup.resume();
    expect(backup.status, BackupStatus.choose);
    await save();
    expect(cloud.pushes, 0);
    expect(cloud.saved, 'Savings');
  });

  test('the phone does not open when a failed restore cannot be noted', () {
    cloud.offline = true;
    memory.broken = true;
    expect(backup.restoreNewPhone(), throwsStateError);
  });

  test('a late restore is settled only once the phone saved it', () async {
    cloud
      ..saved = 'Savings'
      ..offline = true;
    await backup.restoreNewPhone();
    cloud.offline = false;
    final before = book.durableRevision;
    await backup.resume();
    expect(has('Savings'), isTrue);
    expect(memory.todo, BackupTodo.restore);

    await backup.bookSaved(before);
    expect(memory.todo, BackupTodo.restore);
    await save();
    expect(memory.todo, BackupTodo.none);
    expect(backup.status, BackupStatus.saved);
  });

  test('an untouched book looks for a copy an older version missed', () async {
    cloud.saved = 'Savings';
    await backup.load();
    await backup.resume();
    expect(has('Savings'), isTrue);
  });

  test('an empty cloud lets the phone back up', () async {
    cloud.offline = true;
    await backup.restoreNewPhone();
    addRecords();
    cloud.offline = false;
    await backup.retry();
    expect(cloud.saved, contains('New'));
    expect(memory.todo, BackupTodo.none);
    expect(backup.savedAt, isNotNull);
  });

  group('when both have records', () {
    setUp(() async {
      memory.todo = BackupTodo.restore;
      cloud.saved = 'Savings';
      addRecords();
      await backup.load();
      await backup.resume();
      expect(backup.status, BackupStatus.choose);
    });

    test('the backup can replace the phone', () async {
      await backup.useCloudCopy();
      await save();
      expect(has('Savings'), isTrue);
      expect(has('New'), isFalse);
      expect(backup.status, BackupStatus.saved);
    });

    test('the phone can replace the backup', () async {
      await backup.usePhoneCopy();
      expect(cloud.saved, contains('New'));
      expect(backup.status, BackupStatus.saved);
    });
  });

  test('a failed upload is remembered and tried on the next open', () async {
    addRecords();
    cloud.offline = true;
    await save();
    expect(backup.status, BackupStatus.saveFailed);
    expect(memory.todo, BackupTodo.push);

    cloud.offline = false;
    backup = reopen();
    await backup.load();
    await backup.resume();
    expect(cloud.saved, contains('New'));
    expect(memory.todo, BackupTodo.none);
  });

  test('uploads run one at a time and the last edit is sent', () async {
    addRecords();
    cloud.gate = Completer();
    final first = save();
    await pumpEventQueue();
    book.addAccount(_account('late', 'Late'));
    await save();
    cloud.gate!.complete();
    await first;
    expect(cloud.mostAtOnce, 1);
    expect(cloud.pushes, 2);
    expect(cloud.saved, contains('Late'));
  });

  group('a second device', () {
    /// Another phone saved its own book after this one's last upload.
    Future<void> otherDeviceSaves() async {
      addRecords();
      await save();
      cloud
        ..saved = 'New,Theirs'
        ..mark = 'other';
    }

    test('is not overwritten by the next save here', () async {
      await otherDeviceSaves();
      book.addAccount(_account('more', 'More'));
      await save();

      expect(cloud.saved, 'New,Theirs');
      expect(backup.status, BackupStatus.choose);
      expect(has('More'), isTrue, reason: 'nothing is lost on the phone');

      // Still held after a restart.
      backup = reopen();
      await backup.load();
      await backup.resume();
      await save();
      expect(cloud.saved, 'New,Theirs');
      expect(backup.status, BackupStatus.choose);
    });

    test('is noticed on opening, before anything is added', () async {
      await otherDeviceSaves();
      backup = reopen();
      await backup.load();
      await backup.resume();
      expect(backup.status, BackupStatus.choose);
      expect(cloud.pushes, 1);
    });

    test('can be replaced or restored by choice', () async {
      await otherDeviceSaves();
      await backup.resume();
      await backup.usePhoneCopy();
      expect(cloud.saved, isNot(contains('Theirs')));
      expect(backup.status, BackupStatus.saved);

      cloud
        ..saved = 'Theirs'
        ..mark = 'other';
      await backup.resume();
      await backup.useCloudCopy();
      expect(memory.marks, ['other']);
      await save();
      expect(has('Theirs'), isTrue);
      expect(backup.status, BackupStatus.saved);
    });

    test('that saves after the choice is asked about again', () async {
      await otherDeviceSaves();
      await backup.resume();
      cloud
        ..saved = 'Newer'
        ..mark = 'newer';
      await backup.usePhoneCopy();
      expect(cloud.saved, 'Newer');
      expect(backup.status, BackupStatus.choose);
    });
  });

  test('one phone is never asked, even after a lost reply', () async {
    addRecords();
    cloud.losesReply = true;
    await save();
    expect(backup.status, BackupStatus.saveFailed);

    cloud.losesReply = false;
    backup = reopen();
    await backup.load();
    await backup.resume();
    expect(backup.status, BackupStatus.saved);
    expect(memory.marks, [cloud.mark]);
  });

  test('after an update, only missing records are asked about', () async {
    addRecords();
    cloud.saved = 'New';
    await save();
    expect(backup.status, BackupStatus.saved);

    memory.marks = const [];
    cloud
      ..saved = 'New,Theirs'
      ..mark = '';
    backup = reopen();
    await backup.load();
    await save();
    expect(cloud.saved, 'New,Theirs');
    expect(backup.status, BackupStatus.choose);
  });

  test('only a copy with records counts as a saved book', () {
    expect(SupabaseDbService.hasCloudBook({}), isFalse);
    expect(
      SupabaseDbService.hasCloudBook({
        'accounts': [
          {'kind': 'income'},
        ],
      }),
      isFalse,
    );
    expect(
      SupabaseDbService.hasCloudBook({
        'accounts': [
          {'kind': 'asset'},
        ],
      }),
      isTrue,
    );
  });
}
