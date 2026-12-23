import 'dart:async';

import 'package:flutter/material.dart';

import '../../application/cloud_backup.dart';
import '../theme.dart';
import 'confirm_removal.dart';
import 'control_animation.dart';

/// Lets the owner settle a phone and a backup that both hold records. Each
/// choice removes the other copy, so it is confirmed first.
Future<void> chooseBackup(BuildContext context, CloudBackup backup) async {
  final useCloud = await showModalBottomSheet<bool>(
    context: context,
    sheetAnimationStyle: sheetStyleOf(context),
    showDragHandle: true,
    builder: (sheet) => SafeArea(
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Which records should we keep?', style: K.h2),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Your backup and this phone have different records. They can\'t be joined.',
                style: K.body,
              ),
            ),
            ListTile(
              leading: Icon(Icons.cloud_download_outlined, color: K.muted),
              title: const Text('Restore the backup'),
              subtitle: const Text('Replaces the records on this phone'),
              onTap: () => Navigator.pop(sheet, true),
            ),
            ListTile(
              leading: Icon(Icons.smartphone_rounded, color: K.muted),
              title: const Text('Keep this phone\'s records'),
              subtitle: const Text('Replaces the backup'),
              onTap: () => Navigator.pop(sheet, false),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    ),
  );
  if (useCloud == null || !context.mounted) return;
  final sure = await confirmRemoval(
    context,
    title: useCloud ? 'Replace this phone\'s records?' : 'Replace the backup?',
    message: useCloud
        ? 'The records you added on this phone will be removed. This can\'t be undone.'
        : 'The records in your backup will be removed. This can\'t be undone.',
    action: 'Replace',
  );
  if (!sure) return;
  unawaited(useCloud ? backup.useCloudCopy() : backup.usePhoneCopy());
}
