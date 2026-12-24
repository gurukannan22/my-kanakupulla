import 'dart:async';

import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/application/earlier_copies.dart';
import 'package:finance_app/data/exact_book.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/supabase_db.dart';
import 'package:finance_app/domain/ledger.dart';
import 'package:flutter_test/flutter_test.dart';

import 'fake_cloud.dart';
import 'full_book.dart';

/// A signed-in phone that saves every change the way the app does.
class _Phone {
  _Phone(this.cloud, this.name, {AppController? book})
    : book = book ?? decodeBook(null, 'Owner'),
      memory = FakeBackupMemory(name) {
    _start();
  }

  final FakeCloud cloud;
  final String name;
  final FakeBackupMemory memory;
  AppController book;
  late CloudBackup backup;
  int _seen = 0, signedOut = 0;

  void _start() {
    backup = CloudBackup(
      copy: FakeCloudCopy(cloud, book, device: name),
      memory: memory,
      book: book,
    )..onSignedOut = () async => signedOut++;
    _seen = book.durableRevision;
    book.addListener(_save);
  }

  void _save() {
    if (book.durableRevision == _seen) return;
    final revision = _seen = book.durableRevision;
    unawaited(Future(() => backup.bookSaved(revision)));
  }

  Future<void> open() async {
    await backup.load();
    await backup.sync();
    await settle();
  }

  /// Closes the app and opens the same book again.
  Future<void> reopen() async {
    final text = exactBook(book);
    backup.dispose();
    book.dispose();
    book = bookFromExact(text, 'Owner');
    _start();
    await open();
  }

  Future<void> check() async {
    await backup.sync(quiet: true);
    await settle();
  }

  Future<void> settle() => pumpEventQueue(times: 80);

  void add(String id, [int opening = 100000]) => book.addAccount(
    LedgerAccount(
      id: id,
      name: id,
      kind: AccountKind.asset,
      ownerId: 'me',
      openingPaise: opening,
    ),
  );

  Set<String> get names => {
    for (final a in book.ledger.accountsFor('me')) a.name,
  };

  void dispose() {
    backup.dispose();
    book.dispose();
  }
}

void main() {
  late FakeCloud cloud;
  final phones = <_Phone>[];

  // ignore: library_private_types_in_public_api
  _Phone phone(String name, {AppController? book}) {
    final p = _Phone(cloud, name, book: book);
    phones.add(p);
    return p;
  }

  setUp(() => cloud = FakeCloud());
  tearDown(() {
    for (final p in phones) {
      p.dispose();
    }
    phones.clear();
  });

  Future<(_Phone, _Phone)> pair() async {
    final a = phone('a');
    await a.open();
    a.add('Bank');
    await a.settle();
    final b = phone('b');
    await b.open();
    expect(b.names, contains('Bank'));
    return (a, b);
  }

  group('one phone', () {
    test('sends each change and then has nothing left to send', () async {
      final a = phone('a');
      await a.open();
      a.add('Bank');
      await a.settle();
      expect(a.backup.status, BackupStatus.saved);
      expect(cloud.book, contains('"Bank"'));
      final uploads = cloud.uploads;
      await a.check();
      await a.reopen();
      expect(cloud.uploads, uploads);
      expect(cloud.fetches, lessThanOrEqualTo(1));
    });

    test('sends what it could not send before closing', () async {
      final a = phone('a');
      await a.open();
      cloud.offline = true;
      a.add('Bank');
      await a.settle();
      expect(a.backup.status, BackupStatus.failed);
      cloud.offline = false;
      await a.reopen();
      expect(a.backup.status, BackupStatus.saved);
      expect(cloud.book, contains('"Bank"'));
    });

    test('an offline check with nothing to send stays backed up', () async {
      final a = phone('a');
      await a.open();
      a.add('Bank');
      await a.settle();
      cloud.offline = true;
      await a.check();
      expect(a.backup.status, BackupStatus.saved);
    });

    test('a lost reply neither repeats nor loses records', () async {
      final a = phone('a');
      await a.open();
      cloud.losesReply = true;
      a.add('Bank');
      await a.settle();
      cloud.losesReply = false;
      a.add('Trip');
      await a.settle();
      expect(a.names, containsAll(['Bank', 'Trip']));
      expect(a.memory.copies, isEmpty);
      expect(a.backup.status, BackupStatus.saved);
    });

    test('uploads one at a time and ends with the last edit', () async {
      final a = phone('a');
      await a.open();
      for (var i = 0; i < 5; i++) {
        a.add('Account $i');
        await pumpEventQueue(times: 2);
      }
      await a.settle();
      expect(cloud.mostAtOnce, 1);
      expect(cloud.book, contains('Account 4'));
    });
  });

  group('two phones', () {
    test('a change on one shows on the other', () async {
      final (a, b) = await pair();
      b.add('Trip');
      await b.settle();
      await a.check();
      expect(a.names, containsAll(['Bank', 'Trip']));
      expect(sameExactBook(exactBook(a.book), exactBook(b.book)), isTrue);
    });

    test('changes made offline on both are kept', () async {
      final (a, b) = await pair();
      cloud.offline = true;
      a.add('From a');
      b.add('From b');
      await a.settle();
      await b.settle();
      cloud.offline = false;
      await a.check();
      await b.check();
      await a.check();
      for (final p in [a, b]) {
        expect(p.names, containsAll(['Bank', 'From a', 'From b']));
        expect(p.backup.status, BackupStatus.saved);
      }
    });

    test('uploads that cross lose nothing', () async {
      final (a, b) = await pair();
      // b stores its copy after a has looked, just before a stores its own.
      cloud.beforeUpload = () async {
        b.add('From b');
        await b.settle();
      };
      a.add('From a');
      // Long enough for b's upload inside a's.
      await a.settle();
      await a.settle();
      expect(cloud.book, isNot(contains('From b')));
      await b.check();
      await a.check();
      expect(a.names, containsAll(['From a', 'From b']));
      expect(b.names, containsAll(['From a', 'From b']));
    });

    test('a removed account stays removed', () async {
      final (a, b) = await pair();
      a.add('Trip');
      await a.settle();
      await b.check();
      final cash = a.book.ledger
          .accountsFor('me')
          .firstWhere((x) => x.name == 'Trip');
      expect(a.book.deleteAccount(cash), isTrue);
      await a.settle();
      expect(a.names, isNot(contains('Trip')));
      await b.check();
      b.add('Wallet');
      await b.settle();
      await a.check();
      for (final p in [a, b]) {
        expect(p.names, isNot(contains('Trip')));
        expect(p.names, contains('Wallet'));
      }
      // The book before the removal can still be brought back.
      expect(b.memory.copies.last.book, contains('"Trip"'));
    });

    test('they settle without sending the same book back and forth', () async {
      final (a, b) = await pair();
      b.add('Trip');
      await b.settle();
      await a.check();
      final uploads = cloud.uploads;
      for (var i = 0; i < 3; i++) {
        await a.check();
        await b.check();
      }
      expect(cloud.uploads, uploads);
    });

    test('every kind of record arrives', () async {
      final a = phone('a', book: fullBook());
      await a.open();
      final b = phone('b');
      await b.open();
      expect(sameExactBook(exactBook(b.book), exactBook(a.book)), isTrue);
      b.add('Trip');
      await b.settle();
      await a.check();
      expect(sameExactBook(exactBook(b.book), exactBook(a.book)), isTrue);
    });

    test('a phone with its own records joins without losing any', () async {
      final a = phone('a');
      await a.open();
      a.add('Bank');
      await a.settle();
      final b = phone('b')..add('Offline');
      await b.settle();
      await b.open();
      await a.check();
      expect(a.names, containsAll(['Bank', 'Offline']));
      expect(b.names, containsAll(['Bank', 'Offline']));
      expect(b.memory.copies.map((c) => c.reason), contains(CopyReason.phone));
    });
  });

  group('a new phone', () {
    test('that cannot reach the cloud never replaces it', () async {
      final a = phone('a');
      await a.open();
      a.add('Bank');
      await a.settle();
      cloud.offline = true;
      final b = phone('b');
      await b.backup.restoreNewPhone();
      expect(b.backup.status, BackupStatus.failed);
      b.add('Trip');
      await b.settle();
      expect(cloud.book, isNot(contains('Trip')));
      cloud.offline = false;
      await b.check();
      expect(b.names, containsAll(['Bank', 'Trip']));
    });

    test('leaves a copy from a newer app alone', () async {
      final a = phone('a');
      await a.open();
      a.add('Bank');
      await a.settle();
      final before = cloud.book;
      cloud.newer = true;
      final b = phone('b');
      await b.open();
      b.add('Trip');
      await b.settle();
      expect(b.backup.status, BackupStatus.outdated);
      expect(cloud.book, before);
    });

    test('merges a copy written by an older app', () async {
      final a = phone('a');
      await a.open();
      a.add('Bank');
      await a.settle();
      final old = phone('old')..add('Old phone');
      cloud
        ..book = exactBook(old.book)
        ..state = const CloudState();
      await a.check();
      expect(a.names, containsAll(['Bank', 'Old phone']));
      expect(cloud.book, allOf(contains('"Bank"'), contains('"Old phone"')));
    });
  });

  group('signed-in devices', () {
    test('are listed with this phone first', () async {
      final (a, b) = await pair();
      await a.check();
      expect(a.backup.devices.map((d) => d.id), ['a', 'b']);
      expect(b.backup.devices.map((d) => d.id), ['b', 'a']);
    });

    test('one can sign out another, which sends its changes first', () async {
      final (a, b) = await pair();
      await a.check();
      cloud.offline = true;
      b.add('Unsent');
      await b.settle();
      cloud.offline = false;
      expect(await a.backup.signOutDevices('b'), isTrue);
      expect(a.backup.devices.last.signOut, isTrue);
      await b.check();
      expect(b.signedOut, 1);
      await a.check();
      expect(a.names, contains('Unsent'));
      expect(a.backup.devices.map((d) => d.id), ['a']);
      expect(a.signedOut, 0);
    });

    test('all others can be signed out together', () async {
      final (a, b) = await pair();
      final c = phone('c');
      await c.open();
      await a.check();
      expect(await a.backup.signOutDevices(), isTrue);
      await b.check();
      await c.check();
      expect([a.signedOut, b.signedOut, c.signedOut], [0, 1, 1]);
      await a.check();
      expect(a.backup.devices.map((d) => d.id), ['a']);
    });

    test('a request that did not reach the cloud is reported', () async {
      final (a, _) = await pair();
      await a.check();
      cloud.offline = true;
      expect(await a.backup.signOutDevices('b'), isFalse);
      expect(a.backup.devices.any((d) => d.signOut), isFalse);
    });

    test('a phone that signs out itself leaves the list', () async {
      final (a, b) = await pair();
      await b.backup.leave();
      await a.check();
      expect(b.signedOut, 0);
      expect(a.backup.devices.map((d) => d.id), ['a']);
    });
  });

  group('while the app is open', () {
    test('a change shows on the other device without a check', () async {
      final (a, b) = await pair();
      a.backup.startLive();
      b.backup.startLive();
      a.add('Savings');
      await a.settle();
      expect(b.names, contains('Savings'));
      b.add('Wallet');
      await b.settle();
      expect(a.names, contains('Wallet'));
      final uploads = cloud.uploads;
      await a.settle();
      expect(cloud.uploads, uploads, reason: 'nothing is sent back and forth');
    });

    test('changes made on both at once reach both', () async {
      final (a, b) = await pair();
      a.backup.startLive();
      b.backup.startLive();
      a.add('Savings');
      b.add('Wallet');
      await a.settle();
      await b.settle();
      expect(a.names, containsAll(['Savings', 'Wallet']));
      expect(b.names, containsAll(['Savings', 'Wallet']));
    });

    test('a sign-out from the main phone takes effect at once', () async {
      final (a, b) = await pair();
      await a.check();
      b.backup.startLive();
      expect(await a.backup.signOutDevices(), isTrue);
      await b.settle();
      expect(b.signedOut, 1);
      expect(a.signedOut, 0);
      expect(cloud.listeners, isEmpty);
    });

    test('a closed app stops listening', () async {
      final (a, b) = await pair();
      b.backup
        ..startLive()
        ..stopLive();
      a.add('Savings');
      await a.settle();
      expect(b.names, isNot(contains('Savings')));
    });
  });

  group('the main phone', () {
    test('is the first one, and only it can sign out others', () async {
      final (a, b) = await pair();
      await a.check();
      expect([a.backup.isMain, b.backup.isMain], [true, false]);
      expect(await b.backup.signOutDevices('a'), isFalse);
      await a.check();
      expect(a.signedOut, 0);
    });

    test('can be changed', () async {
      final (a, b) = await pair();
      expect(await b.backup.becomeMain(), isTrue);
      await a.check();
      expect([a.backup.isMain, b.backup.isMain], [false, true]);
      cloud.offline = true;
      expect(await a.backup.becomeMain(), isFalse);
      cloud.offline = false;
      await a.check();
      expect(a.backup.isMain, isFalse);
    });

    test('passes to the next device when it signs out alone', () async {
      final (a, b) = await pair();
      await a.backup.leave();
      await b.check();
      expect(b.backup.isMain, isTrue);
    });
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
