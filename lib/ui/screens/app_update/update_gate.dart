import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/app_update.dart';
import '../../common/app_update_state.dart';
import '../../common/control_animation.dart';
import '../../common/dialog_actions.dart';
import '../../common/header_block.dart';
import '../../common/page_tint.dart';
import '../../theme.dart';

/// Looks for a newer version when the app opens or comes back. It asks once
/// about each version that can wait, and replaces [child] only when this
/// version may no longer be used.
class UpdateGate extends ConsumerStatefulWidget {
  const UpdateGate({super.key, required this.child});
  final Widget child;

  @override
  ConsumerState<UpdateGate> createState() => _UpdateGateState();
}

class _UpdateGateState extends ConsumerState<UpdateGate>
    with WidgetsBindingObserver {
  bool _asking = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) => _look());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) unawaited(_look());
  }

  Future<void> _look() async {
    if (!mounted) return;
    await ref.read(foundUpdateProvider.notifier).check();
    if (!mounted || _asking) return;
    final found = ref.read(foundUpdateProvider);
    if (found == null || found.need != UpdateNeed.available) return;
    _asking = true;
    try {
      await _ask(found.release);
    } finally {
      _asking = false;
    }
  }

  Future<void> _ask(AppRelease release) async {
    final updates = ref.read(appUpdatesProvider);
    if (updates == null || await updates.asked(release.code)) return;
    // Never interrupt a form or another page. It asks on the next return.
    if (!mounted || ModalRoute.of(context)?.isCurrent != true) return;
    final update = await showSnappyDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Update available'),
        scrollable: true,
        content: Text(
          [
            'Version ${release.name} is ready.',
            if (release.notes.isNotEmpty) release.notes,
          ].join('\n\n'),
        ),
        actions: [
          DialogActions(
            children: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('Later'),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('Update'),
              ),
            ],
          ),
        ],
      ),
    );
    await updates.rememberAsked(release.code);
    if (update == true && mounted) await openUpdate(context, ref, release);
  }

  @override
  Widget build(BuildContext context) {
    final found = ref.watch(foundUpdateProvider);
    return found?.need == UpdateNeed.required
        ? UpdateRequiredScreen(release: found!.release)
        : widget.child;
  }
}

class UpdateRequiredScreen extends ConsumerWidget {
  const UpdateRequiredScreen({super.key, required this.release});
  final AppRelease release;

  @override
  Widget build(BuildContext context, WidgetRef ref) => PageTint.scope(
    color: PageTint.slate,
    child: AnnotatedRegion(
      value: SystemUiOverlayStyle.light,
      child: Scaffold(
        backgroundColor: PageTint.slate,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(K.s5, K.s5, K.s5, K.s4),
            child: OnHeader(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    child: Center(
                      child: SingleChildScrollView(
                        child: Column(
                          children: [
                            const Icon(
                              Icons.system_update_rounded,
                              size: 64,
                              color: K.onTint,
                            ),
                            const SizedBox(height: K.s5),
                            Semantics(
                              header: true,
                              child: Text(
                                'Update to keep using Kanakupulla',
                                textAlign: TextAlign.center,
                                style: K.h1.copyWith(color: K.onTint),
                              ),
                            ),
                            const SizedBox(height: K.s3),
                            Text(
                              'This version no longer works. Install version '
                              '${release.name} over it to keep your records. '
                              'Don’t uninstall the app first.',
                              textAlign: TextAlign.center,
                              style: K.headerNote,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: K.onTint,
                      foregroundColor: PageTint.slate,
                    ),
                    onPressed: () => openUpdate(context, ref, release),
                    icon: const Icon(Icons.download_rounded),
                    label: const Text('Download update'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ),
  );
}
