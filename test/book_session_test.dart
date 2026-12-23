import 'dart:async';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/book_session.dart';
import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/data/in_memory_ledger.dart';
import 'package:flutter_test/flutter_test.dart';

AppController newBook() => AppController(repo: InMemoryLedger(), local: true);

class _Uploads implements CloudCopy, BackupMemory {
  int pushes = 0;
  BackupTodo todo = BackupTodo.push;

  @override
  Future<bool> push(String mark) async => ++pushes > 0;
  @override
  Future<String> readMark() async => '';
  @override
  String markOf(Object copy) => '';
  @override
  bool onPhone(Object copy) => true;
  @override
  Future<List<String>> readMarks() async => const [];
  @override
  Future<void> writeMarks(List<String> marks) async {}
  @override
  Future<Object?> fetch() async => null;
  @override
  Future<void> restore(Object copy) async {}
  @override
  Future<BackupTodo> readTodo() async => todo;
  @override
  Future<void> writeTodo(BackupTodo value) async => todo = value;
  @override
  Future<DateTime?> readSavedAt() async => null;
  @override
  Future<void> writeSavedAt(DateTime at) async {}
}

void main() {
  test('opening a book sends the upload an earlier session missed', () async {
    final book = newBook();
    final cloud = _Uploads();
    final session = BookSession(
      open: () async {
        final backup = CloudBackup(copy: cloud, memory: cloud, book: book);
        book.cloudBackup = backup;
        await backup.load();
        return OpenBook(
          controller: book,
          save: (_) async {},
          close: () async {},
        );
      },
      onStatusChanged: () {},
    );
    addTearDown(session.dispose);
    await session.load();
    await pumpEventQueue();
    expect(cloud.pushes, 1);
    expect(cloud.todo, BackupTodo.none);
  });

  test('a reopened book waits for pending writes and the old close', () async {
    final writeStarted = Completer<void>();
    final allowWrite = Completer<void>();
    final events = <String>[];
    final book = newBook();
    final first = BookSession(
      open: () async => OpenBook(
        controller: book,
        save: (book) async {
          final revision = book.durableRevision;
          if (!writeStarted.isCompleted) {
            events.add('save started');
            writeStarted.complete();
            await allowWrite.future;
          }
          events.add('saved $revision');
        },
        close: () async {
          events.add('closed');
        },
      ),
      onStatusChanged: () {},
    );

    await first.load();
    book.setAppearance('dark');
    await writeStarted.future;
    book.setLock(true);
    first.dispose();

    final second = BookSession(
      open: () async {
        events.add('reopened');
        return OpenBook(
          controller: newBook(),
          save: (_) async {},
          close: () async {},
        );
      },
      onStatusChanged: () {},
    );
    addTearDown(second.dispose);

    final reopening = second.load();
    expect(events, ['save started']);
    allowWrite.complete();
    await reopening;

    expect(events, [
      'save started',
      'saved 1',
      'saved 2',
      'closed',
      'reopened',
    ]);
    expect(second.status, BookSessionStatus.ready);
  });

  test('a newer edit still saves if the preceding write fails', () async {
    final firstWriteStarted = Completer<void>();
    final failFirstWrite = Completer<void>();
    final saved = <(int, bool)>[];
    final events = <String>[];
    final book = newBook();
    var attempts = 0;
    final first = BookSession(
      open: () async => OpenBook(
        controller: book,
        save: (controller) async {
          final snapshot = (controller.durableRevision, controller.lockEnabled);
          if (++attempts == 1) {
            firstWriteStarted.complete();
            await failFirstWrite.future;
            throw StateError('temporary write failure');
          }
          saved.add(snapshot);
          events.add('saved');
        },
        close: () async => events.add('closed'),
      ),
      onStatusChanged: () {},
    );

    await first.load();
    book.setAppearance('dark');
    await firstWriteStarted.future;
    book.setLock(true);
    first.dispose();

    final reopened = BookSession(
      open: () async {
        events.add('reopened');
        return OpenBook(
          controller: newBook(),
          save: (_) async {},
          close: () async {},
        );
      },
      onStatusChanged: () {},
    );
    addTearDown(reopened.dispose);
    final opening = reopened.load();
    failFirstWrite.complete();
    await opening;

    expect(saved, [(2, true)]);
    expect(attempts, 2);
    expect(events, ['saved', 'closed', 'reopened']);
  });

  test('a disposed session closes a late open before the next one', () async {
    final openingStarted = Completer<void>();
    final allowOpen = Completer<void>();
    final events = <String>[];
    final first = BookSession(
      open: () async {
        openingStarted.complete();
        await allowOpen.future;
        return OpenBook(
          controller: newBook(),
          save: (_) async {},
          close: () async {
            events.add('closed');
          },
        );
      },
      onStatusChanged: () {},
    );
    final firstLoad = first.load();
    await openingStarted.future;
    first.dispose();

    final second = BookSession(
      open: () async {
        events.add('reopened');
        return OpenBook(
          controller: newBook(),
          save: (_) async {},
          close: () async {},
        );
      },
      onStatusChanged: () {},
    );
    addTearDown(second.dispose);

    final reopening = second.load();
    allowOpen.complete();
    await firstLoad;
    await reopening;
    expect(events, ['closed', 'reopened']);
    expect(first.controller, isNull);
  });

  test('retries a failed write without replacing the opened book', () async {
    final states = <BookSessionStatus>[];
    final failed = Completer<void>();
    final saved = Completer<void>();
    final book = newBook();
    var writes = 0;
    late final BookSession session;
    session = BookSession(
      open: () async => OpenBook(
        controller: book,
        save: (_) async {
          if (++writes == 1) throw StateError('temporary failure');
        },
        close: () async {},
      ),
      onStatusChanged: () {
        states.add(session.status);
        if (session.status == BookSessionStatus.saveFailed) failed.complete();
        if (states.length == 3) saved.complete();
      },
    );
    addTearDown(session.dispose);

    await session.load();
    book.setLock(true);
    await failed.future;
    session.save();
    await saved.future;
    expect(states, [
      BookSessionStatus.ready,
      BookSessionStatus.saveFailed,
      BookSessionStatus.ready,
    ]);
    expect(session.controller, same(book));
    expect(book.lockEnabled, isTrue);
    expect(writes, 2);
  });
}
