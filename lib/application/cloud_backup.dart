import 'dart:async';
import 'dart:developer' as developer;
import 'dart:math' as math;

import 'app_controller.dart';
import 'earlier_copies.dart';

/// How long a signed-in device goes without saying it is still in use.
const _checkInEvery = Duration(hours: 24);

/// How long a signed-out device stays listed for its next check.
const _showLeavingFor = Duration(days: 30);

/// The cloud copy was written by a newer app. Reading or replacing it here
/// would lose records, so the app must be updated first.
class NewerCloudCopy implements Exception {
  const NewerCloudCopy();
}

/// A device signed in to this account.
class SignedInDevice {
  const SignedInDevice({
    required this.id,
    required this.name,
    required this.seen,
    DateTime? since,
    this.system = '',
    this.app = '',
    this.phone,
    this.main = false,
    this.signOut = false,
  }) : since = since ?? seen;

  final String id, name;

  /// Its system and app version, such as "Android 16" and "1.0.0 (1)". Empty
  /// when not known.
  final String system, app;
  final String? phone;

  /// When it signed in and when it was last used.
  final DateTime since, seen;

  /// The phone that can sign out the others. At most one device has this.
  final bool main;

  /// Asked to sign out the next time it connects.
  final bool signOut;

  SignedInDevice leaving() => _with(main: false, signOut: true);
  SignedInDevice asMain(bool main) => _with(main: main, signOut: signOut);

  SignedInDevice _with({required bool main, required bool signOut}) =>
      SignedInDevice(
        id: id,
        name: name,
        seen: seen,
        since: since,
        system: system,
        app: app,
        phone: phone,
        main: main,
        signOut: signOut,
      );
}

/// What this device tells the others about itself.
typedef ThisDevice = ({
  String id,
  String name,
  String system,
  String app,
  String? phone,
  DateTime? signedInAt,
});

/// What the cloud copy says about itself, without its records.
///
/// [mark] names the upload that wrote it, as `install:count`. [seen] holds the
/// newest upload of every install whose changes are included.
class CloudState {
  const CloudState({
    this.mark = '',
    this.seen = const {},
    this.devices = const [],
  });

  final String mark;
  final Map<String, int> seen;
  final List<SignedInDevice> devices;

  bool includes(String other) {
    if (other.isEmpty) return false;
    if (other == mark) return true;
    final part = other.lastIndexOf(':');
    if (part < 0) return false;
    final count = int.tryParse(other.substring(part + 1));
    return count != null && (seen[other.substring(0, part)] ?? 0) >= count;
  }
}

/// A book this phone and the cloud copy named [mark] both had.
class SyncPoint {
  const SyncPoint({required this.mark, required this.seen, required this.book});

  final String mark, book;
  final Map<String, int> seen;
}

/// The phone's book and the cloud copy put together, not yet applied.
class CloudMerge {
  const CloudMerge({
    required this.book,
    required this.cloud,
    required this.changesPhone,
    required this.sameAsCloud,
    required this.risky,
  });

  /// The merged book and the cloud's book, as text.
  final String book, cloud;
  final bool changesPhone, sameAsCloud;

  /// A value was chosen over another, or a record leaves this phone.
  final bool risky;
}

/// A book ready to send. [text] is what a [SyncPoint] keeps.
class CloudUpload {
  const CloudUpload(this.text, this.send);

  final String text;
  final Future<void> Function(CloudState state) send;
}

/// The hosted copy of one owner's book.
///
/// Every call throws when it fails, so a failure is never mistaken for an
/// empty cloud or a finished backup.
abstract interface class CloudCopy {
  /// This device in the signed-in list, or null when that is not known.
  ThisDevice? get thisDevice;

  /// Calls [changed] when any device writes the cloud copy, until the returned
  /// function is called. It may miss changes, so timed checks go on too.
  void Function() listen(void Function() changed);

  /// Null when the cloud holds no summary of a book.
  Future<CloudState?> readState();

  /// The whole copy, or null when nothing was ever saved.
  Future<({CloudState state, Object copy})?> fetch();

  /// The book on this phone as text.
  String phoneBook();

  /// Whether two texts hold the same records.
  bool same(String a, String b);

  /// Replaces the book on this phone with [copy].
  void restore(Object copy);

  /// Works out both books together. [base] is the last text both had.
  Future<CloudMerge> merge(Object copy, String? base);

  /// Shows [book] on this phone, keeping what belongs to the device only.
  void apply(String book);

  CloudUpload prepare();
}

/// Sync notes kept beside the book on this device.
abstract interface class BackupMemory {
  /// Names this install. It never changes and is not the owner's identity.
  Future<String> installId();

  /// Newest first.
  Future<List<SyncPoint>> readPoints();

  /// Older points may be dropped, but not the one for the mark [keep].
  Future<void> addPoint(SyncPoint point, {String keep});
  Future<DateTime?> readSavedAt();
  Future<void> writeSavedAt(DateTime at);

  /// Keeps a copy of a book before it changes. One that is not [important] is
  /// skipped when there is already a copy from the same day.
  Future<void> keepCopy(
    String book,
    CopyReason reason, {
    required bool important,
  });
}

enum BackupStatus { idle, checking, saving, saved, failed, outdated }

/// Keeps the book the same on every signed-in device.
///
/// The phone's own database is always written first. A cloud copy this phone
/// has not seen is merged into the book, never swapped for it, and the result
/// is uploaded. What each upload included travels with it, so when two devices
/// upload at once the next check still finds and merges both.
class CloudBackup {
  CloudBackup({
    required this.copy,
    required this.memory,
    required this.book,
    DateTime Function()? now,
  }) : now = now ?? DateTime.now;

  final CloudCopy copy;
  final BackupMemory memory;
  final AppController book;
  final DateTime Function() now;

  /// Called once when another device signed this one out.
  Future<void> Function()? onSignedOut;

  final _listeners = <void Function()>[];
  BackupStatus _status = BackupStatus.idle;
  DateTime? _savedAt;
  List<SignedInDevice> _devices = const [];
  List<SyncPoint>? _points;
  String? _install;

  /// The newest book revision written to this phone's database.
  int _saved = -1;

  /// The revision the cloud copy is known to hold.
  int? _sent;

  /// A cloud copy taken into the book but not yet saved on the phone.
  ({int revision, SyncPoint? point})? _waiting;

  /// Devices to sign out with the next upload.
  final _signOut = <String>{};
  bool _leaving = false, _takeMain = false;
  Future<void>? _running;
  bool _again = false, _recheck = false, _disposed = false;
  void Function()? _stopListening;

  BackupStatus get status => _status;
  DateTime? get savedAt => _savedAt;

  /// Changes have waited on this phone for long enough to tell the owner. A
  /// short time without internet is normal.
  bool get late {
    final at = _savedAt;
    return _status == BackupStatus.failed &&
        (at == null || now().difference(at) > const Duration(days: 1));
  }

  bool get busy =>
      _status == BackupStatus.checking || _status == BackupStatus.saving;
  String? get thisDeviceId => copy.thisDevice?.id;

  /// Whether this is the phone that can sign out the others.
  bool get isMain => _devices.any((d) => d.main && d.id == thisDeviceId);

  /// Signed-in devices, this one first and then the latest used. One that was
  /// asked to sign out long ago stays in the cloud list but is not shown.
  List<SignedInDevice> get devices => [
    for (final d in _devices)
      if (!d.signOut || now().difference(d.seen) <= _showLeavingFor)
        _signOut.contains(d.id) ? d.leaving() : d,
  ];

  void addListener(void Function() listener) => _listeners.add(listener);
  void removeListener(void Function() listener) => _listeners.remove(listener);

  /// Reads the sync notes without contacting the cloud.
  Future<void> load() async {
    _savedAt = await memory.readSavedAt();
    _saved = book.durableRevision;
    if (_savedAt != null) _set(BackupStatus.saved);
  }

  /// Brings the cloud copy to a phone with an empty book, before it opens.
  Future<void> restoreNewPhone() async {
    _savedAt = await memory.readSavedAt();
    await sync();
  }

  /// The book was saved on this phone up to [revision].
  Future<void> bookSaved(int revision) {
    _saved = math.max(_saved, revision);
    return sync();
  }

  /// Sends and takes in changes. A [quiet] check shows nothing unless there
  /// is something to do.
  Future<void> sync({bool quiet = false}) {
    if (_disposed) return Future.value();
    if (_running case final running?) {
      if (!quiet) _again = true;
      return running;
    }
    return _running = _run(quiet).whenComplete(() => _running = null);
  }

  /// Takes in changes from other devices as they happen, while the app is open.
  void startLive() {
    if (!_disposed) _stopListening ??= copy.listen(_changedElsewhere);
  }

  void stopLive() {
    _stopListening?.call();
    _stopListening = null;
  }

  void _changedElsewhere() {
    // A check already under way may have read the cloud before this change.
    _recheck = _running != null;
    unawaited(sync(quiet: true));
  }

  Future<void> _run(bool quiet) async {
    do {
      _again = _recheck = false;
      try {
        await _syncOnce(quiet);
      } on NewerCloudCopy {
        _set(BackupStatus.outdated);
      } catch (error, stack) {
        developer.log(
          'Cloud sync failed: ${error.runtimeType}',
          name: 'backup',
          stackTrace: stack,
        );
        // Nothing is waiting to be sent, so the last backup still stands.
        _set(
          _savedAt != null && _sent == book.durableRevision
              ? BackupStatus.saved
              : BackupStatus.failed,
        );
      }
      quiet = !_again;
    } while ((_again || _recheck) && !_disposed);
  }

  Future<void> _syncOnce(bool quiet) async {
    if (!await _finishWaiting() || _disposed) return;
    if (!quiet) _set(BackupStatus.checking);
    var cloud = await copy.readState();
    if (_disposed) return;
    var points = _points ??= await memory.readPoints();
    final known = cloud != null && points.any((p) => p.mark == cloud!.mark);
    if (!known || cloud.mark.isEmpty) {
      final found = await copy.fetch();
      if (_disposed) return;
      cloud = found?.state;
      if (found != null &&
          (found.state.mark.isEmpty ||
              !points.any((p) => p.mark == found.state.mark))) {
        _set(BackupStatus.checking);
        await _takeIn(found.state, found.copy, points);
        if (!await _finishWaiting() || _disposed) return;
        points = _points!;
      }
    }
    _readDevices(cloud);
    if (_leaving) {
      await _leaveAsAsked(cloud);
      return;
    }

    if (_sent == book.durableRevision && known && !_devicesChanged(cloud)) {
      _set(BackupStatus.saved);
      return;
    }
    await _send(cloud, points);
  }

  /// Writes the sync point of a merge once the merged book is on the phone.
  /// False while that save is still to come; it starts another sync.
  Future<bool> _finishWaiting() async {
    final waiting = _waiting;
    if (waiting == null) return true;
    if (_saved < waiting.revision) return false;
    if (waiting.point case final point?) await _keepPoint(point, point.mark);
    _waiting = null;
    return true;
  }

  Future<void> _keepPoint(SyncPoint point, String keep) async {
    await memory.addPoint(point, keep: keep);
    _points = await memory.readPoints();
  }

  Future<void> _takeIn(
    CloudState cloud,
    Object found,
    List<SyncPoint> points,
  ) async {
    final seen = _joined([
      if (points.isNotEmpty) points.first.seen,
      cloud.seen,
    ]);
    SyncPoint? pointFor(String text) => cloud.mark.isEmpty
        ? null
        : SyncPoint(mark: cloud.mark, seen: seen, book: text);

    if (points.isEmpty && book.personalBookUntouched) {
      copy.restore(found);
      _waiting = (
        revision: book.durableRevision,
        point: pointFor(copy.phoneBook()),
      );
      return;
    }

    final base = points.where((p) => cloud.includes(p.mark)).firstOrNull;
    while (!_disposed) {
      final revision = book.durableRevision;
      final before = copy.phoneBook();
      final merged = await copy.merge(found, base?.book);
      if (merged.changesPhone) {
        final important = merged.risky || base == null;
        await memory.keepCopy(before, CopyReason.phone, important: important);
        if (important && !merged.sameAsCloud) {
          await memory.keepCopy(
            merged.cloud,
            CopyReason.cloud,
            important: true,
          );
        }
      }
      // An edit made meanwhile must be part of the merge.
      if (_disposed || book.durableRevision != revision) continue;
      if (merged.changesPhone) copy.apply(merged.book);
      _waiting = (
        revision: merged.changesPhone ? book.durableRevision : _saved,
        // The same records: keep the phone's own text, so nothing is sent back.
        point: pointFor(merged.sameAsCloud ? copy.phoneBook() : merged.cloud),
      );
      return;
    }
  }

  Future<void> _send(CloudState? cloud, List<SyncPoint> points) async {
    final revision = book.durableRevision;
    final upload = copy.prepare();
    final shared = cloud == null || cloud.mark.isEmpty
        ? null
        : points.where((p) => p.mark == cloud.mark).firstOrNull;
    if (shared != null &&
        !_devicesChanged(cloud) &&
        (shared.book == upload.text || copy.same(shared.book, upload.text))) {
      _sent = revision;
      await _markSaved(changed: _savedAt == null);
      return;
    }
    // The phone's own copy comes first. Its save starts another sync.
    if (_saved < revision) return;
    _set(BackupStatus.saving);

    final install = _install ??= await memory.installId();
    var seen = _joined([
      for (final p in points) p.seen,
      if (cloud != null) cloud.seen,
    ]);
    final count = (seen[install] ?? 0) + 1;
    seen = {...seen, install: count};
    final next = CloudState(
      mark: '$install:$count',
      seen: seen,
      devices: _nextDevices(cloud),
    );
    // Written before sending, so an upload whose answer is lost is known.
    await _keepPoint(
      SyncPoint(mark: next.mark, seen: seen, book: upload.text),
      cloud?.mark ?? '',
    );
    final latest = await copy.readState();
    if (_disposed) return;
    if ((latest?.mark ?? '') != (cloud?.mark ?? '')) {
      // Another device was quicker. Take its changes in first.
      _again = true;
      return;
    }
    await upload.send(next);
    if (_disposed) return;
    _devices = _sorted(next.devices);
    _signOut.removeWhere(
      (id) => !next.devices.any((d) => d.id == id && !d.signOut),
    );
    if (isMain) _takeMain = false;
    _sent = revision;
    await _markSaved(changed: true);
  }

  Future<void> _markSaved({required bool changed}) async {
    if (changed) {
      final at = _savedAt = now();
      try {
        await memory.writeSavedAt(at);
      } catch (_) {
        // Only the time shown after a restart is lost.
      }
    }
    _set(BackupStatus.saved);
  }

  static Map<String, int> _joined(List<Map<String, int>> all) {
    final result = <String, int>{};
    for (final seen in all) {
      for (final e in seen.entries) {
        result[e.key] = math.max(result[e.key] ?? 0, e.value);
      }
    }
    return result;
  }

  // Signed-in devices

  void _readDevices(CloudState? cloud) {
    final listed = cloud?.devices ?? const <SignedInDevice>[];
    _signOut.removeWhere((id) => !listed.any((d) => d.id == id && !d.signOut));
    final self = thisDeviceId;
    if (listed.any((d) => d.id == self && d.signOut)) _leaving = true;
    final before = _devices;
    _devices = _sorted(_withMain(listed));
    if (!_sameDevices(before, _devices)) _notify();
  }

  bool _sameDevices(List<SignedInDevice> a, List<SignedInDevice> b) =>
      a.length == b.length &&
      Iterable<int>.generate(a.length).every(
        (i) =>
            a[i].id == b[i].id &&
            a[i].name == b[i].name &&
            a[i].seen == b[i].seen &&
            a[i].since == b[i].since &&
            a[i].phone == b[i].phone &&
            a[i].app == b[i].app &&
            a[i].system == b[i].system &&
            a[i].main == b[i].main &&
            a[i].signOut == b[i].signOut,
      );

  List<SignedInDevice> _sorted(List<SignedInDevice> all) =>
      [...all]..sort((a, b) {
        if (a.id == thisDeviceId) return -1;
        if (b.id == thisDeviceId) return 1;
        return b.seen.compareTo(a.seen);
      });

  /// Whether the list in the cloud must be written again.
  bool _devicesChanged(CloudState? cloud) {
    if (_signOut.isNotEmpty || _leaving || _takeMain) return true;
    final self = copy.thisDevice;
    if (self == null) return false;
    final listed = cloud?.devices.where((d) => d.id == self.id).firstOrNull;
    return listed == null ||
        self.phone != listed.phone ||
        (cloud?.devices.any((d) => _superseded(d, self)) ?? false) ||
        listed.app != self.app ||
        listed.system != self.system ||
        now().difference(listed.seen) > _checkInEvery;
  }

  /// The first phone signed in is the main one until another is chosen, or
  /// when the chosen one has signed out.
  static List<SignedInDevice> _withMain(List<SignedInDevice> all) {
    final active = all.where((d) => !d.signOut);
    if (active.isEmpty || active.any((d) => d.main)) return all;
    final first = active.reduce((a, b) => b.since.isBefore(a.since) ? b : a);
    return [for (final d in all) d.id == first.id ? d.asMain(true) : d];
  }

  bool _samePhone(SignedInDevice row, ThisDevice self) =>
      self.phone != null && row.phone == self.phone;

  bool _superseded(SignedInDevice row, ThisDevice self) {
    if (_leaving || row.id == self.id || self.phone == null) return false;
    if (_samePhone(row, self)) return true;
    // A refreshed token or a restarted app does not start a new sign-in.
    final signedInAt = self.signedInAt;
    return row.phone == null &&
        (!row.main || _takeMain) &&
        !row.signOut &&
        !_signOut.contains(row.id) &&
        self.system.isNotEmpty &&
        self.name != 'Phone' &&
        row.name == self.name &&
        row.system == self.system &&
        signedInAt != null &&
        row.seen.isBefore(signedInAt);
  }

  List<SignedInDevice> _nextDevices(CloudState? cloud) {
    final self = copy.thisDevice;
    final at = now();
    final listed = cloud?.devices ?? const <SignedInDevice>[];
    final before = listed.where((d) => d.id == self?.id).firstOrNull;
    final samePhone = [
      if (self != null && !_leaving)
        for (final d in listed)
          if (_samePhone(d, self)) d,
    ];
    var since = before?.since ?? self?.signedInAt ?? at;
    for (final d in samePhone) {
      if (d.since.isBefore(since)) since = d.since;
    }
    return _withMain([
      if (self != null && !_leaving)
        SignedInDevice(
          id: self.id,
          name: self.name,
          system: self.system,
          app: self.app,
          seen: at,
          phone: self.phone,
          since: since,
          main:
              _takeMain ||
              (before?.main ?? false) ||
              samePhone.any((d) => d.main),
        ),
      for (final d in listed)
        if (d.id != self?.id && (self == null || !_superseded(d, self)))
          _signOut.contains(d.id)
              ? d.leaving()
              : _takeMain && !_leaving
              ? d.asMain(false)
              : d,
    ]);
  }

  /// Makes this the phone that can sign out the others. True once stored.
  Future<bool> becomeMain() async {
    _takeMain = true;
    await sync();
    final done = !_takeMain;
    _takeMain = false;
    return done;
  }

  /// Signs out other devices, at once when they are open or else the next time
  /// they connect. Null means all of them. Only the main phone can do this.
  /// True once the request is stored in the cloud.
  Future<bool> signOutDevices([String? id]) async {
    if (!isMain) return false;
    _signOut.addAll([
      for (final d in _devices)
        if (d.id != thisDeviceId && !d.signOut && (id == null || d.id == id))
          d.id,
    ]);
    _notify();
    await sync();
    final done = _signOut.isEmpty;
    if (!done) {
      _signOut.clear();
      _notify();
    }
    return done;
  }

  /// Takes this device off the list before its owner signs out here.
  Future<void> leave() async {
    onSignedOut = null;
    _leaving = true;
    try {
      await sync();
    } finally {
      dispose();
    }
  }

  Future<void> _leaveAsAsked(CloudState? cloud) async {
    final asked = onSignedOut;
    onSignedOut = null;
    var retry = false;
    try {
      await _send(cloud, _points ?? const []);
      // Another device uploaded meanwhile, or a save here is still to come.
      retry = _again || _saved < book.durableRevision;
      if (retry) onSignedOut = asked;
    } finally {
      // Changes that could not be sent stay in this phone's own database.
      if (!retry && asked != null && !_disposed) {
        dispose();
        unawaited(asked());
      }
    }
  }

  void _set(BackupStatus status) {
    if (_disposed || status == _status) return;
    _status = status;
    _notify();
  }

  void _notify() {
    if (_disposed) return;
    for (final listener in [..._listeners]) {
      listener();
    }
  }

  void dispose() {
    _disposed = true;
    stopLive();
    _listeners.clear();
  }
}
