import 'dart:convert';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

import 'sign_in.dart';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:local_auth/local_auth.dart';

import '../../app_state.dart';
import '../../data/local_book.dart';
import '../../data/mcp_action.dart';
import '../../data/personal_sync.dart';
import '../../data/backup.dart';
import '../../data/reminders.dart';
import '../../data/statements.dart';
import '../theme.dart' show money;
import '../widgets.dart';

class DataControls extends StatefulWidget {
  const DataControls({super.key, this.pickAiAction});
  final Future<McpAction?> Function()? pickAiAction;
  @override
  State<DataControls> createState() => _DataControlsState();
}

class _DataControlsState extends State<DataControls> {
  bool busy = false;
  String message = '';
  Future<void> run(Future<void> Function() fn) async {
    if (busy) return;
    setState(() {
      busy = true;
      message = '';
    });
    try {
      await fn();
    } catch (_) {
      message = 'Could not complete this action. Check the file, passphrase or device settings.';
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  Future<bool> confirm(
    String text, {
    String? details,
    String approve = 'Continue',
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          title: Text(text),
          content: details == null
              ? null
              : SingleChildScrollView(child: Text(details)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(c, true),
              child: Text(approve),
            ),
          ],
        ),
      ) ??
      false;
  Future<String?> password(bool create) {
    var value = '', error = '';
    return showDialog<String>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (ctx, set) => AlertDialog(
          title: Text(
            create ? 'Choose a backup passphrase' : 'Backup passphrase',
          ),
          content: TextField(
            obscureText: true,
            onChanged: (s) => value = s,
            decoration: InputDecoration(
              labelText: 'Passphrase',
              errorText: error.isEmpty ? null : error,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (value.length < 12) {
                  set(() => error = 'Use at least 12 characters');
                  return;
                }
                Navigator.pop(ctx, value);
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> backup(AppController app) async {
    final pass = await password(true);
    if (pass == null) return;
    final raw = await compute(sealBackup, (encodeBook(app), pass));
    final uri = await FilePicker.saveFile(
      fileName: 'kanakupulla.backup',
      bytes: utf8.encode(raw),
    );
    if (uri != null) message = 'Encrypted backup saved.';
  }

  Future<void> restore(AppController app) async {
    final file = await FilePicker.pickFile();
    if (file == null || !mounted) return;
    if ((await file.length() ?? 50000001) > 50000000) {
      throw const FormatException();
    }
    if (!mounted) return;
    final pass = await password(false);
    if (pass == null) return;
    final raw = await compute(openBackup, (
      utf8.decode(await file.readAsBytes()),
      pass,
    ));
    final restored = decodeBook(raw, app.profileName);
    if (!mounted ||
        !await confirm(
          'Replace this personal book with ${restored.transactions.length} backed-up transactions?',
        )) {
      return;
    }
    app.restorePersonal(restored);
    message = 'Personal book restored.';
  }

  Future<McpAction?> pickAiChange() async {
    final file = await FilePicker.pickFile();
    if (file == null || !mounted) return null;
    if ((await file.length() ?? 64001) > 64000) {
      throw const FormatException('Choose one encrypted AI change file.');
    }
    if (!mounted) return null;
    final pass = await password(false);
    if (pass == null || !mounted) return null;
    final sealed = utf8.decode(await file.readAsBytes());
    return compute(openMcpAction, (sealed, pass));
  }

  Future<void> reviewAiChange(AppController app) async {
    try {
      final action = await (widget.pickAiAction ?? pickAiChange)();
      if (action == null || !mounted) return;
      final target = reviewMcpAction(app, action);
      final original = target.original;
      final value = money(action.amountPaise, showPaise: true);
      final date = action.date.toIso8601String().substring(0, 10);
      final description = original == null
          ? 'Add ${action.kind.name}: ${action.title} · $value. Category: ${action.category}.'
          : 'Change ${original.title} from ${money(original.amountPaise, showPaise: true)} to $value. This does not verify it against a statement.';
      if (!await confirm(
            'Apply this AI change?',
            details:
                '${target.account.name} · $date\n\n$description\n\nOnly your personal book will change.',
            approve: 'Apply change',
          ) ||
          !mounted) {
        return;
      }
      applyMcpAction(app, action);
      message = 'AI change applied to your personal book.';
    } on FormatException catch (e) {
      message = e.message;
    }
  }

  Future<void> cloud(AppController app, bool upload) async {
    final db = Supabase.instance.client, user = db.auth.currentUser!.id;
    final row = await db
        .from('personal_backups')
        .select(upload ? 'revision' : 'revision,ciphertext')
        .eq('owner_id', user)
        .maybeSingle();
    if (!mounted) return;
    if (!upload && row == null) {
      message = 'No saved cloud backup.';
      return;
    }
    if (upload &&
        row != null &&
        !await confirm('Replace your existing encrypted cloud backup?')) {
      return;
    }
    if (!mounted) return;
    final pass = await password(upload);
    if (pass == null || !mounted) return;
    if (upload) {
      final encrypted = await compute(sealBackup, (encodeBook(app), pass));
      if (!mounted || db.auth.currentUser?.id != user) return;
      if (row == null) {
        await db.from('personal_backups').insert({'ciphertext': encrypted});
      } else {
        final random = Random.secure();
        String hex(int n) => List.generate(
          n,
          (_) => random.nextInt(16).toRadixString(16),
        ).join();
        final revision = '${hex(8)}-${hex(4)}-4${hex(3)}-8${hex(3)}-${hex(12)}';
        final changed = await db
            .from('personal_backups')
            .update({'ciphertext': encrypted, 'revision': revision})
            .eq('owner_id', user)
            .eq('revision', row['revision'])
            .select()
            .maybeSingle();
        if (changed == null) {
          message = 'The cloud backup changed on another device. Try again.';
          return;
        }
      }
      message = 'Encrypted cloud backup saved.';
    } else {
      final restored = decodeBook(
        await compute(openBackup, (row!['ciphertext'] as String, pass)),
        app.profileName,
      );
      if (!mounted ||
          !await confirm('Replace your local book with the cloud backup?')) {
        return;
      }
      app.restorePersonal(restored);
      message = 'Cloud backup restored.';
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    final sync = SyncScope.of(context);
    return SubPage(
      eyebrow: 'Settings',
      title: 'Data and display',
      children: [
        for (final section in [
          'Net worth',
          'Monthly summary',
          'Spending breakdown',
        ])
          SwitchListTile(
            title: Text(section),
            subtitle: const Text('Show on Home'),
            value: !app.hiddenSections.contains(section),
            onChanged: (on) => app.setHidden(section, !on),
          ),
        if (sync != null) ...[
          SwitchListTile(
            title: const Text('Sync personal book across devices'),
            subtitle: Text(sync.status),
            value: sync.enabled,
            onChanged: busy || sync.busy
                ? null
                : (on) => run(() async {
                    if (!on) {
                      await sync.disable();
                      return;
                    }
                    final pass = await password(true);
                    if (pass != null) await sync.enable(pass);
                  }),
          ),
          if (sync.enabled)
            TextButton(
              onPressed: sync.busy ? null : () => run(sync.sync),
              child: const Text('Sync now'),
            ),
          if (sync.conflict)
            for (final action in [SyncAction.download, SyncAction.upload])
              TextButton(
                onPressed: sync.busy
                    ? null
                    : () => run(() async {
                        final useCloud = action == SyncAction.download;
                        if (await confirm(
                          useCloud
                              ? 'Replace local records with the cloud copy?'
                              : 'Replace cloud records with this device copy?',
                        )) {
                          await sync.sync(choice: action);
                        }
                      }),
                child: Text(
                  action == SyncAction.download
                      ? 'Keep cloud copy'
                      : 'Keep this device copy',
                ),
              ),
          if (!sync.enabled)
            TextButton(
              onPressed: busy
                  ? null
                  : () => run(() async {
                      if (await confirm('Delete the cloud sync copy?')) {
                        await sync.deleteRemote();
                      }
                    }),
              child: const Text('Delete cloud sync copy'),
            ),
        ],
        ExpansionTile(
          title: const Text('Transaction history'),
          children: [
            for (final e in app.history.reversed.where(
              (e) => e['workspace'] == app.workspace,
            ))
              ListTile(
                title: Text('${e['action']} · ${e['title']}'),
                subtitle: Text('${e['time']} · ${e['category']}'),
              ),
          ],
        ),
        if (app.local)
          SwitchListTile(
            title: const Text('Require device unlock'),
            value: app.lockEnabled,
            onChanged: busy
                ? null
                : (value) => run(() async {
                    if (await LocalAuthentication().authenticate(
                      localizedReason: 'Change Kanakupulla app lock',
                    )) {
                      app.setLock(value);
                    }
                  }),
          ),
        ListTile(
          title: const Text('Export activity as CSV'),
          subtitle: const Text(
            'Readable spreadsheet for the current workspace',
          ),
          onTap: busy
              ? null
              : () => run(() async {
                  final uri = await FilePicker.saveFile(
                    fileName: 'activity.csv',
                    mimeType: 'text/csv',
                    bytes: utf8.encode(ledgerCsv(app.transactions)),
                  );
                  if (uri != null) message = 'CSV saved.';
                }),
        ),
        if (app.local) ...[
          if (AuthScope.maybeOf(context)?.signedIn ?? false) ...[
            ListTile(
              title: const Text('Save encrypted cloud backup'),
              onTap: busy ? null : () => run(() => cloud(app, true)),
            ),
            ListTile(
              title: const Text('Restore cloud backup'),
              onTap: busy ? null : () => run(() => cloud(app, false)),
            ),
            ListTile(
              title: const Text('Delete cloud backup'),
              onTap: busy
                  ? null
                  : () => run(() async {
                      final db = Supabase.instance.client;
                      if (await confirm(
                        'Permanently delete your encrypted cloud backup?',
                      )) {
                        await db
                            .from('personal_backups')
                            .delete()
                            .eq('owner_id', db.auth.currentUser!.id);
                        message = 'Cloud backup deleted.';
                      }
                    }),
            ),
          ],
          ListTile(
            title: const Text('Save encrypted backup'),
            onTap: busy ? null : () => run(() => backup(app)),
          ),
          ListTile(
            title: const Text('Restore encrypted backup'),
            onTap: busy ? null : () => run(() => restore(app)),
          ),
          if (app.workspace == 'me')
            ListTile(
              title: const Text('Review AI change'),
              subtitle: const Text(
                'Open an encrypted proposal and approve it yourself',
              ),
              onTap: busy ? null : () => run(() => reviewAiChange(app)),
            ),
          ListTile(
            title: const Text('Erase personal book on this device'),
            onTap: busy
                ? null
                : () => run(() async {
                    if (await confirm(
                      'Permanently erase this personal book on this device?',
                    )) {
                      if(sync?.enabled==true){
                        if(sync!.busy){message='A sync is in progress. Try again when it finishes.';return;}
                        await sync.disable();
                      }
                      for(final item in app.items.where((i)=>i.date!=null)){await cancelReminder(item);}
                      app.setSmsReview(false,[]);app.restorePersonal(decodeBook(null, app.profileName));
                      message = 'Personal records erased.';
                    }
                  }),
          ),
        ],
        if (busy) const LinearProgressIndicator(),
        if (message.isNotEmpty) Notice(message),
      ],
    );
  }
}
