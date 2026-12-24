import 'package:flutter/material.dart';

import '../../../application/app_controller.dart';
import '../../../application/book_transfer.dart';
import '../../common/control_animation.dart';
import '../../common/dialog_actions.dart';
import '../../theme.dart';

String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

String bookSize(OtherBook book) =>
    '${_count(book.records, 'record')} and ${_count(book.accounts, 'account')}';

/// Asks before adding the records kept on this phone without an account.
Future<void> offerOldRecords(BuildContext context, AppController app) async {
  final transfer = app.transfer;
  final old = transfer?.beforeSignIn;
  if (transfer == null || old == null) return;
  final messenger = ScaffoldMessenger.of(context);
  final add = await showSnappyDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Add your earlier records?'),
      content: Text(
        'This phone has ${bookSize(old)} from before you signed in. '
        'Adding them saves them to this account. Nothing you have now is '
        'removed, but an account you entered in both places shows twice.',
      ),
      actions: [
        DialogActions(
          children: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Leave out'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Add'),
            ),
          ],
        ),
      ],
    ),
  );
  if (add == null) return;
  String done;
  try {
    if (add) {
      await old.add();
      done = 'Your earlier records are added';
    } else {
      await transfer.leaveOut();
      done = 'Left on this phone. Add them any time in More > Backup file';
    }
  } catch (_) {
    done = 'Couldn\'t do that. Your records are unchanged';
  }
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(done)));
}

/// Asks for a backup file's password. Null when cancelled.
Future<String?> askBackupPassword(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  bool optional = false,
}) => showSnappyDialog<String>(
  context: context,
  builder: (_) => _PasswordDialog(
    title: title,
    message: message,
    action: action,
    optional: optional,
  ),
);

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({
    required this.title,
    required this.message,
    required this.action,
    required this.optional,
  });
  final String title, message, action;
  final bool optional;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _password = TextEditingController();
  bool _hidden = true;
  String? _error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _done() {
    if (!widget.optional && _password.text.isEmpty) {
      setState(() => _error = 'Enter the password');
      return;
    }
    Navigator.pop(context, _password.text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.message),
          const SizedBox(height: K.s4),
          TextField(
            controller: _password,
            obscureText: _hidden,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _done(),
            decoration: InputDecoration(
              labelText: widget.optional ? 'Password (optional)' : 'Password',
              errorText: _error,
              suffixIcon: IconButton(
                tooltip: _hidden ? 'Show password' : 'Hide password',
                onPressed: () => setState(() => _hidden = !_hidden),
                icon: Icon(
                  _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      DialogActions(
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _done, child: Text(widget.action)),
        ],
      ),
    ],
  );
}
