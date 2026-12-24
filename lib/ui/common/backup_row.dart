import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/cloud_backup.dart';
import '../theme.dart';
import 'app_update_state.dart';
import 'book_scope.dart';
import 'full_date.dart';
import 'menu_row.dart';

/// How the cloud copy is doing. Tapping it fixes what can be fixed.
class BackupRow extends ConsumerWidget {
  const BackupRow({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(cloudBackupProvider);
    if (state == null) return const SizedBox.shrink();
    final backup = state.backup;
    void retry() => unawaited(backup.sync());
    final at = state.savedAt?.toLocal();
    final last = at == null
        ? null
        : 'Last backed up ${fullDate(at)}, '
              '${TimeOfDay.fromDateTime(at).format(context)}';
    final (icon, tone, text, onTap) = switch (state.status) {
      BackupStatus.idle || BackupStatus.saved => (
        Icons.cloud_done_outlined,
        K.sage,
        last ?? 'Starts after your next change',
        null,
      ),
      BackupStatus.checking => (
        Icons.cloud_sync_outlined,
        K.blue,
        'Checking…',
        null,
      ),
      BackupStatus.saving => (
        Icons.cloud_upload_outlined,
        K.blue,
        'Backing up…',
        null,
      ),
      BackupStatus.failed => (
        Icons.cloud_off_outlined,
        K.peach,
        'Not backed up yet. Your records are safe on this phone. Tap to try again.',
        retry,
      ),
      BackupStatus.outdated => (
        Icons.system_update_outlined,
        K.sand,
        'Your backup is from a newer version. Tap to update the app.',
        () => updateForBackup(context, ref, backup),
      ),
    };
    return MenuRow(
      icon: icon,
      tone: tone,
      title: 'Backup',
      subtitle: text,
      onTap: onTap,
    );
  }
}
