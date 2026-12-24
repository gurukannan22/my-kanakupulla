import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/app_updates.dart';
import '../../application/cloud_backup.dart';
import '../../domain/app_update.dart';
import 'menu_row.dart';

final appUpdatesProvider = Provider<AppUpdates?>(
  (ref) => null,
  dependencies: [],
);

typedef FoundUpdate = ({AppRelease release, UpdateNeed need});

/// The update this phone could install, or null when there is none or it is
/// not known. Not knowing never stops the app from opening.
final foundUpdateProvider = NotifierProvider<FoundUpdateNotifier, FoundUpdate?>(
  FoundUpdateNotifier.new,
  dependencies: [appUpdatesProvider],
);

class FoundUpdateNotifier extends Notifier<FoundUpdate?> {
  static const _checkEvery = Duration(hours: 1);
  DateTime? _checkedAt;
  bool _checking = false;

  @override
  FoundUpdate? build() {
    ref.watch(appUpdatesProvider);
    _checkedAt = null;
    return null;
  }

  Future<void> check() async {
    final updates = ref.read(appUpdatesProvider);
    final last = _checkedAt;
    if (updates == null ||
        _checking ||
        (last != null && DateTime.now().difference(last) < _checkEvery)) {
      return;
    }
    _checking = true;
    try {
      final installed = await updates.installedCode();
      final release = await updates.latest();
      if (!ref.mounted) return;
      _checkedAt = DateTime.now();
      final need = release?.needFor(installed) ?? UpdateNeed.none;
      state = need == UpdateNeed.none ? null : (release: release!, need: need);
    } catch (_) {
      // No internet or no answer. Tried again when the app is next opened.
    } finally {
      _checking = false;
    }
  }
}

/// Opens the download page, or says that it could not.
Future<void> openUpdate(
  BuildContext context,
  WidgetRef ref,
  AppRelease release,
) async {
  final messenger = ScaffoldMessenger.of(context);
  final opened = await ref.read(appUpdatesProvider)?.open(release.url) ?? false;
  if (opened || !messenger.mounted) return;
  messenger.showSnackBar(
    SnackBar(content: Text('Open ${release.url} in your browser to update.')),
  );
}

/// Opens the update that a newer cloud copy waits for. Tries the copy again
/// when no update is known, as this phone may already have it.
Future<void> updateForBackup(
  BuildContext context,
  WidgetRef ref,
  CloudBackup backup,
) async {
  if (ref.read(foundUpdateProvider) == null) {
    await ref.read(foundUpdateProvider.notifier).check();
    if (!context.mounted) return;
  }
  if (ref.read(foundUpdateProvider)?.release case final release?) {
    return openUpdate(context, ref, release);
  }
  final messenger = ScaffoldMessenger.of(context);
  await backup.sync();
  if (backup.status != BackupStatus.outdated || !messenger.mounted) return;
  messenger.showSnackBar(
    const SnackBar(
      content: Text(
        'Could not find the update. Check your internet connection and try again later.',
      ),
    ),
  );
}

/// Shown in More while a newer version is waiting.
class UpdateRow extends ConsumerWidget {
  const UpdateRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final release = ref.watch(foundUpdateProvider)?.release;
    if (release == null) return const SizedBox.shrink();
    return MenuRow(
      icon: Icons.system_update_rounded,
      title: 'Update available',
      subtitle: 'Version ${release.name}',
      onTap: () => openUpdate(context, ref, release),
    );
  }
}
