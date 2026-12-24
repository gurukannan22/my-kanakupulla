import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/device_services.dart';
import '../../domain/lists.dart';
import '../common/book_scope.dart';
import '../common/push_page.dart';
import '../screens/dues/dues_screen.dart';
import '../screens/entry_form/entry_form_screen.dart';
import '../screens/import_review/import_review.dart';
import '../screens/lists/lists_screen.dart';

/// Opens the Quick log form when a payment prompt asks for one, and the page
/// chosen by holding the app icon. A request is only set after the device
/// session is unlocked.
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
      final app = ref.read(bookControllerProvider);
      final id = app.takeCaptureRequest();
      if (id != null) {
        openEntryForm(context, EntryKind.expense, captureId: id);
      }
      if (app.takeReminderRequest() case final reminder?) {
        openReminder(context, app, reminder);
      }
      if (app.takeSharedStatement() case final file?) {
        // Statements belong to the private book.
        if (app.together) app.setWorkspace('me');
        pushPage(context, ImportReview(file: file));
      }
      switch (app.takeShortcutRequest()) {
        case AppShortcut.expense:
          openEntryForm(context, EntryKind.expense);
        case AppShortcut.income:
          openEntryForm(context, EntryKind.income);
        case AppShortcut.transfer:
          openEntryForm(context, EntryKind.transfer);
        case AppShortcut.shopping:
          pushPage(context, const ListsScreen(initialType: ListType.shopping));
        case null:
          break;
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
    ref.listen(
      bookStateProvider.select((book) => book.controller.shortcutRequest),
      (_, shortcut) {
        if (shortcut != null) _schedule();
      },
    );
    ref.listen(
      bookStateProvider.select((book) => book.controller.reminderRequest),
      (_, reminder) {
        if (reminder != null) _schedule();
      },
    );
    ref.listen(
      bookStateProvider.select((book) => book.controller.sharedStatement),
      (_, file) {
        if (file != null) _schedule();
      },
    );
    return widget.child;
  }
}
