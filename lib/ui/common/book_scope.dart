import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;

import '../../application/app_controller.dart';
import '../../domain/ledger.dart';
import 'tag_looks.dart';

final bookControllerProvider = Provider<AppController>(
  (ref) => throw StateError('No book is open'),
  dependencies: [],
);

final _bookRevisionProvider = NotifierProvider.autoDispose<_BookRevision, int>(
  _BookRevision.new,
  dependencies: [bookControllerProvider],
);

class _BookRevision extends Notifier<int> {
  @override
  int build() {
    final controller = ref.watch(bookControllerProvider);
    void changed() => state++;
    controller.addListener(changed);
    ref.onDispose(() => controller.removeListener(changed));
    return 0;
  }
}

/// Select individual fields for small widgets. Screens that need a full
/// refresh can watch the revision alongside the controller.
final bookStateProvider = Provider.autoDispose(
  (ref) => (
    controller: ref.watch(bookControllerProvider),
    revision: ref.watch(_bookRevisionProvider),
  ),
  dependencies: [bookControllerProvider, _bookRevisionProvider],
);

/// The signed-in owner's cloud copy and how it is doing. Null without a cloud.
final cloudBackupProvider = Provider.autoDispose((ref) {
  final backup = ref.watch(bookControllerProvider).cloudBackup;
  if (backup == null) return null;
  void changed() => ref.invalidateSelf();
  backup.addListener(changed);
  ref.onDispose(() => backup.removeListener(changed));
  return (
    backup: backup,
    status: backup.status,
    savedAt: backup.savedAt,
    devices: backup.devices,
  );
}, dependencies: [bookControllerProvider]);

final bookGoalsProvider = Provider.autoDispose<List<Goal>>(
  (ref) => List.unmodifiable(ref.watch(bookStateProvider).controller.allGoals),
  dependencies: [bookStateProvider],
);

class BookScope extends StatelessWidget {
  const BookScope({
    super.key,
    required this.controller,
    required this.child,
    this.overrides = const [],
  });

  final AppController controller;
  final Widget child;
  final List<Override> overrides;

  @override
  Widget build(BuildContext context) {
    showTagsOf(controller);
    return ProviderScope(
      key: ObjectKey(controller),
      overrides: [
        bookControllerProvider.overrideWithValue(controller),
        ...overrides,
      ],
      child: child,
    );
  }
}
