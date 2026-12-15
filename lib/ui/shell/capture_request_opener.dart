import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../common/book_scope.dart';
import '../screens/entry_form/entry_form_screen.dart';

/// Opens the Quick log form when a payment prompt asks for one. The request
/// is only set after the device session is unlocked.
class CaptureRequestOpener extends ConsumerStatefulWidget {
  const CaptureRequestOpener({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<CaptureRequestOpener> createState() =>
      _CaptureRequestOpenerState();
}

class _CaptureRequestOpenerState extends ConsumerState<CaptureRequestOpener> {
  bool _scheduled = false;

  @override
  void initState() {
    super.initState();
    _schedule();
  }

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      final id = ref.read(bookControllerProvider).takeCaptureRequest();
      if (id != null) {
        openEntryForm(context, EntryKind.expense, captureId: id);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    ref.listen(
      bookStateProvider.select((book) => book.controller.captureRequest),
      (_, id) {
        if (id != null) _schedule();
      },
    );
    return widget.child;
  }
}
