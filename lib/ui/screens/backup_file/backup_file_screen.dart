import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/book_transfer.dart';
import '../../../application/cloud_backup.dart';
import '../../common/app_services.dart';
import '../../common/backup_row.dart';
import '../../common/book_scope.dart';
import '../../common/confirm_removal.dart';
import '../../common/menu_row.dart';
import '../../common/notice.dart';
import '../../common/page_tint.dart';
import '../../common/section_title.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../explore/app_features.dart';
import '../../common/password_dialog.dart';
import 'add_old_records.dart';

/// The cloud copy's state, and an optional copy the owner keeps as a file.
class BackupFileScreen extends ConsumerStatefulWidget implements TintedPage {
  const BackupFileScreen({super.key});

  @override
  Color pageTint(BuildContext context) => AppFeature.backupFile.color;

  @override
  ConsumerState<BackupFileScreen> createState() => _BackupFileScreenState();
}

class _BackupFileScreenState extends ConsumerState<BackupFileScreen> {
  bool _busy = false, _working = false, _failed = false;
  String _message = '';

  /// Runs [work] and shows the line it returns. Null means it was cancelled.
  Future<void> _run(Future<String?> Function() work) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _failed = false;
      _message = '';
    });
    var failed = true;
    String? message;
    try {
      message = await work();
      failed = false;
    } on NewerCloudCopy {
      message = 'This file is from a newer version. Update the app first.';
    } on FormatException {
      message = 'This isn\'t a Kanakupulla backup file, or it is damaged.';
    } catch (_) {
      message = 'That didn\'t work. Your records are unchanged.';
    }
    if (!mounted) return;
    setState(() {
      _busy = false;
      _failed = failed;
      _message = message ?? '';
    });
  }

  /// Shows progress only while the phone works, not while it asks something.
  Future<T> _wait<T>(Future<T> work) async {
    setState(() => _working = true);
    try {
      return await work;
    } finally {
      if (mounted) setState(() => _working = false);
    }
  }

  Future<String?> _save() async {
    final transfer = ref.read(bookControllerProvider).transfer!;
    final device = ref.read(deviceServicesProvider)!;
    final password = await askFilePassword(
      context,
      title: 'Save a backup file',
      message:
          'The file holds all your records. Add a password if others could '
          'open it. A forgotten password can\'t be reset.',
      action: 'Save',
      optional: true,
    );
    if (password == null) return null;
    final text = await _wait(transfer.backupFile(password: password));
    final day = DateTime.now().toIso8601String().substring(0, 10);
    final saved = await device.saveBackupFile(
      fileName: 'kanakupulla-$day.json',
      text: text,
    );
    return saved ? 'Backup file saved.' : null;
  }

  Future<String?> _restore() async {
    final transfer = ref.read(bookControllerProvider).transfer!;
    final text = await ref.read(deviceServicesProvider)!.pickBackupFile();
    if (text == null) return null;
    OtherBook? file;
    var password = '';
    while (file == null) {
      try {
        file = await _wait(transfer.openFile(text, password: password));
      } on BackupLocked catch (locked) {
        if (!mounted) return null;
        final typed = await askFilePassword(
          context,
          title: 'Enter the password',
          message: locked.wrong
              ? 'That password didn\'t open the file. Try again.'
              : 'This backup file is protected.',
          action: 'Open',
        );
        if (typed == null) return null;
        password = typed;
      }
    }
    if (!mounted) return null;
    final sure = await confirmRemoval(
      context,
      title: 'Add these records?',
      message:
          'The file has ${bookSize(file)}. Nothing you have now is removed. '
          'Where both have the same record, the one here stays. Records you '
          'deleted since the file was saved come back.',
      action: 'Add',
      destructive: false,
    );
    if (!sure) return null;
    await _wait(file.add());
    return 'The records are added.';
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final old = app.transfer?.beforeSignIn;
    final ready =
        !_busy &&
        app.transfer != null &&
        ref.watch(deviceServicesProvider) != null;
    return SubPage(
      title: 'Backup file',
      children: [
        if (ref.watch(cloudBackupProvider) != null) ...const [
          SectionTitle('Your account'),
          BackupRow(),
          Padding(
            padding: EdgeInsets.fromLTRB(K.rowPad, 0, K.rowPad, K.s3),
            child: _Note(
              'Every change is saved to your account by itself. A file is only an extra copy.',
            ),
          ),
        ],
        const SectionTitle('Your own copy'),
        MenuRow(
          icon: Icons.save_alt_rounded,
          title: 'Save a backup file',
          subtitle: 'Choose where to keep it',
          onTap: ready ? () => _run(_save) : null,
        ),
        MenuRow(
          icon: Icons.upload_file_rounded,
          title: 'Add records from a file',
          subtitle: 'Bring back what a backup file holds',
          onTap: ready ? () => _run(_restore) : null,
        ),
        if (old != null)
          MenuRow(
            icon: Icons.phone_android_rounded,
            title: 'Records from before you signed in',
            subtitle: '${bookSize(old)}, only on this phone',
            onTap: _busy ? null : () => offerOldRecords(context, app),
          ),
        if (_working) const LinearProgressIndicator(),
        if (_message.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(K.pad, K.s3, K.pad, 0),
            child: Semantics(
              liveRegion: true,
              child: Notice(_message, tone: _failed ? K.noticeWarn : null),
            ),
          ),
      ],
    );
  }
}

class _Note extends StatelessWidget {
  const _Note(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Text(text, style: K.small);
}
