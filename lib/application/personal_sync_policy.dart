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

abstract interface class PersonalSyncControl {
  bool get enabled;
  bool get busy;
  Future<void> sync({SyncAction? choice});
}
