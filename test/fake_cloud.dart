import 'package:finance_app/application/app_controller.dart';
import 'package:finance_app/application/cloud_backup.dart';
import 'package:finance_app/application/earlier_copies.dart';
import 'package:finance_app/data/exact_book.dart';

/// The one hosted copy every fake phone reads and replaces.
class FakeCloud {
  String? book;
  CloudState state = const CloudState();
  bool offline = false, losesReply = false, newer = false;
  int fetches = 0, uploads = 0, running = 0, mostAtOnce = 0;

  /// Runs just before an upload is stored.
  Future<void> Function()? beforeUpload;

  final listeners = <void Function()>{};

  void check() {
    if (offline) throw StateError('offline');
  }
}

/// One phone's way to [cloud], with the merge the app really uses.
class FakeCloudCopy implements CloudCopy {
  FakeCloudCopy(
    this.cloud,
    this.book, {
    this.device = 'phone',
    this.deviceName,
    this.phone,
    this.signedInAt,
  });

  final FakeCloud cloud;
  AppController book;
  final String device;
  final String? deviceName, phone;
  final DateTime? signedInAt;

  @override
  ThisDevice? get thisDevice => (
    id: device,
    name: deviceName ?? device,
    system: 'Android 16',
    app: '1.0.0 (1)',
    phone: phone,
    signedInAt: signedInAt,
  );

  @override
  void Function() listen(void Function() changed) {
    void call() => changed();
    cloud.listeners.add(call);
    return () => cloud.listeners.remove(call);
  }

  @override
  Future<CloudState?> readState() async {
    cloud.check();
    return cloud.book == null ? null : cloud.state;
  }

  @override
  Future<({CloudState state, Object copy})?> fetch() async {
    cloud.check();
    cloud.fetches++;
    if (cloud.newer) throw const NewerCloudCopy();
    final book = cloud.book;
    return book == null ? null : (state: cloud.state, copy: book);
  }

  @override
  String phoneBook() => exactBook(book);

  @override
  bool same(String a, String b) => sameExactBook(a, b);

  @override
  void restore(Object copy) =>
      showBook(book, bookFromExact(copy as String, book.profileName));

  @override
  Future<CloudMerge> merge(Object copy, String? base) async => mergeExactBooks(
    mine: phoneBook(),
    theirs: copy as String,
    base: base,
    profileName: book.profileName,
  );

  @override
  void apply(String text) => showExactBook(book, text);

  @override
  CloudUpload prepare() {
    final text = phoneBook();
    return CloudUpload(text, (state) async {
      cloud.running++;
      if (cloud.running > cloud.mostAtOnce) cloud.mostAtOnce = cloud.running;
      try {
        final before = cloud.beforeUpload;
        cloud.beforeUpload = null;
        await before?.call();
        cloud.check();
        cloud
          ..uploads += 1
          ..book = text
          ..state = state;
        for (final tell in [...cloud.listeners]) {
          tell();
        }
        if (cloud.losesReply) throw StateError('timed out');
      } finally {
        cloud.running--;
      }
    });
  }
}

class FakeBackupMemory implements BackupMemory {
  FakeBackupMemory([this.install = 'install']);

  final String install;
  List<SyncPoint> points = const [];
  DateTime? savedAt;
  final copies = <({String book, CopyReason reason, bool important})>[];

  @override
  Future<String> installId() async => install;
  @override
  Future<List<SyncPoint>> readPoints() async => points;
  @override
  Future<void> addPoint(SyncPoint point, {String keep = ''}) async => points = [
    point,
    for (final p in points)
      if (p.mark != point.mark) p,
  ];
  @override
  Future<DateTime?> readSavedAt() async => savedAt;
  @override
  Future<void> writeSavedAt(DateTime at) async => savedAt = at;
  @override
  Future<void> keepCopy(
    String book,
    CopyReason reason, {
    required bool important,
  }) async => copies.add((book: book, reason: reason, important: important));
}
