import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/cloud_backup.dart';
import '../theme.dart';
import 'book_scope.dart';
import 'choose_backup.dart';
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
    void retry() => unawaited(backup.retry());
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
      BackupStatus.saveFailed => (
        Icons.cloud_off_outlined,
        K.peach,
        'Couldn\'t back up. Your records are safe on this phone. Tap to try again.',
        retry,
      ),
      BackupStatus.restoreFailed => (
        Icons.cloud_off_outlined,
        K.peach,
        'Couldn\'t check your backup. Tap to try again.',
        retry,
      ),
      BackupStatus.choose => (
        Icons.cloud_queue_rounded,
        K.sand,
        'Choose which records to keep',
        () => unawaited(chooseBackup(context, backup)),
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
