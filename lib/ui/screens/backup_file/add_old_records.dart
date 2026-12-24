import 'package:flutter/material.dart';

import '../../../application/app_controller.dart';
import '../../../application/book_transfer.dart';
import '../../common/control_animation.dart';
import '../../common/dialog_actions.dart';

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
