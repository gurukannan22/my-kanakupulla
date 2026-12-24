import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/cloud_backup.dart';
import '../common/app_services.dart';
import '../common/book_scope.dart';
import '../common/push_page.dart';
import '../screens/setup/setup_screen.dart';

/// Opens the short setup once after someone signs in to an empty book. It
/// waits for the cloud, so a returning owner's accounts come in first.
class FirstSetupOpener extends ConsumerStatefulWidget {
  const FirstSetupOpener({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<FirstSetupOpener> createState() => _FirstSetupOpenerState();
}

class _FirstSetupOpenerState extends ConsumerState<FirstSetupOpener> {
  bool _done = false;

  void _check(BackupStatus? status) {
    if (_done || (status != null && status != BackupStatus.saved)) return;
    _done = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || ModalRoute.of(context)?.isCurrent == false) return;
      final app = ref.read(bookControllerProvider);
      if (!app.personalBookUntouched || app.transfer?.beforeSignIn != null) {
        return;
      }
      pushPage(context, const SetupScreen());
    });
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(justSignedInProvider)) {
      _check(ref.watch(cloudBackupProvider)?.status);
    }
    return widget.child;
  }
}
