import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../application/earlier_copies.dart';
import '../../common/book_scope.dart';
import '../../common/confirm_removal.dart';
import '../../common/empty_state.dart';
import '../../common/full_date.dart';
import '../../common/k_card.dart';
import '../../common/menu_row.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';

/// Copies of the book kept on this phone. Any of them can be brought back.
class EarlierCopiesScreen extends ConsumerStatefulWidget {
  const EarlierCopiesScreen({super.key});

  @override
  ConsumerState<EarlierCopiesScreen> createState() =>
      _EarlierCopiesScreenState();
}

class _EarlierCopiesScreenState extends ConsumerState<EarlierCopiesScreen> {
  List<EarlierCopy>? _copies;
  bool _failed = false, _working = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final copies = await ref
          .read(bookControllerProvider)
          .earlierCopies!
          .list();
      if (mounted) {
        setState(() {
          _copies = copies;
          _failed = false;
        });
      }
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  Future<void> _bringBack(EarlierCopy copy) async {
    final app = ref.read(bookControllerProvider);
    final sure = await confirmRemoval(
      context,
      title: 'Go back to this copy?',
      message:
          'Your records become what they were on ${_when(copy)}'
          '${app.cloudBackup == null ? '' : ', on all your devices'}. '
          'Your present records are kept here as a copy.',
      action: 'Go back',
    );
    if (!sure || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    setState(() => _working = true);
    var done = false;
    try {
      done = await app.earlierCopies!.bringBack(copy.id);
    } catch (_) {
      // Nothing changed in the open book.
    }
    if (mounted) setState(() => _working = false);
    messenger
      ..removeCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            done ? 'Your records are back' : 'This copy could not be opened',
          ),
        ),
      );
    if (mounted) await _load();
  }

  String _when(EarlierCopy c) =>
      '${fullDate(c.at)}, ${TimeOfDay.fromDateTime(c.at).format(context)}';

  static String _count(int n, String one) => '$n $one${n == 1 ? '' : 's'}';

  @override
  Widget build(BuildContext context) {
    final copies = _copies;
    return SubPage(
      title: 'Earlier copies',
      subtitle: 'Kept on this phone only, for 30 days.',
      children: [
        if (_failed)
          EmptyState(
            icon: Icons.history_rounded,
            title: 'Couldn\'t open your copies',
            message: 'Your records are not affected.',
            actionLabel: 'Try again',
            onAction: _load,
          )
        else if (copies == null)
          const Center(child: CircularProgressIndicator())
        else if (copies.isEmpty)
          const EmptyState(
            icon: Icons.history_rounded,
            title: 'No copies yet',
            message: 'One is kept each day you use the app.',
          )
        else
          KCard(
            padding: EdgeInsets.zero,
            child: Column(
              children: [
                for (final (i, c) in copies.indexed) ...[
                  if (i > 0) const Divider(height: 1, indent: 63),
                  MenuRow(
                    icon: switch (c.reason) {
                      CopyReason.daily => Icons.today_rounded,
                      CopyReason.phone => Icons.smartphone_rounded,
                      CopyReason.cloud => Icons.cloud_outlined,
                      CopyReason.restore => Icons.history_rounded,
                    },
                    tone: K.blue,
                    title: _when(c),
                    subtitle:
                        '${_count(c.records, 'record')} · '
                        '${_count(c.accounts, 'account')}\n'
                        '${switch (c.reason) {
                          CopyReason.daily => 'Daily copy',
                          CopyReason.phone => 'Before changes from another device',
                          CopyReason.cloud => 'From another device',
                          CopyReason.restore => 'Before you went back',
                        }}',
                    onTap: _working ? null : () => _bringBack(c),
                  ),
                ],
              ],
            ),
          ),
      ],
    );
  }
}
