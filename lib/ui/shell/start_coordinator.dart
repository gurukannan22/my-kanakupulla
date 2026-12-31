import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../application/app_controller.dart';
import '../../application/cloud_backup.dart';
import '../../application/device_services.dart';
import '../../application/home_widgets.dart';
import '../../domain/home_board.dart';
import '../../domain/lists.dart';
import '../common/app_services.dart';
import '../common/book_scope.dart';
import '../common/launch_access.dart';
import '../common/push_page.dart';
import '../common/start_pages_store.dart';
import '../screens/budgets/budgets_screen.dart';
import '../screens/dues/dues_screen.dart';
import '../screens/entry_form/entry_form_screen.dart';
import '../screens/import_review/import_review.dart';
import '../screens/lists/lists_screen.dart';
import '../screens/lists/shopping_list_screen.dart';
import '../screens/setup/setup_screen.dart';
import '../screens/start_pages/permissions_screen.dart';
import '../screens/start_pages/tutorial_screen.dart';

/// Gives Android launch requests priority and offers each start page when
/// the home route is free. Permissions also opens from More.
class StartCoordinator extends ConsumerStatefulWidget {
  const StartCoordinator({super.key, required this.child});

  final Widget child;

  @override
  ConsumerState<StartCoordinator> createState() => _StartCoordinatorState();
}

class _StartCoordinatorState extends ConsumerState<StartCoordinator> {
  bool _scheduled = false;
  bool _unlocked = true;
  bool _watchedFirstChecks = false;
  Timer? _launchDeadline;
  static const _launchWait = Duration(seconds: 2);
  bool _loading = false;
  bool _loaded = false;
  bool _openingRequest = false;
  bool _openingStage = false;
  bool _setupOpened = false;
  Set<StartPage>? _completed;
  final _offered = <StartPage>{};
  ModalRoute<dynamic>? _home;

  void _schedule() {
    if (_scheduled) return;
    _scheduled = true;
    final binding = WidgetsBinding.instance;
    binding.addPostFrameCallback((_) {
      _scheduled = false;
      if (mounted && _unlocked && _launchDeadline == null) _advance();
    });
    binding.ensureVisualUpdate();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final access = LaunchAccess.of(context);
    _unlocked = access?.unlocked ?? true;
    final checks = access?.firstChecks;
    if (!_unlocked || _watchedFirstChecks || checks == null) return;
    _watchedFirstChecks = true;
    _launchDeadline = Timer(_launchWait, _finishLaunchWait);
    unawaited(checks.then((_) => _finishLaunchWait()));
  }

  void _finishLaunchWait() {
    if (!mounted || _launchDeadline == null) return;
    _launchDeadline?.cancel();
    _launchDeadline = null;
    _schedule();
  }

  @override
  void dispose() {
    _launchDeadline?.cancel();
    super.dispose();
  }

  Future<void> _load(StartPagesStore? store) async {
    _loading = true;
    try {
      _completed = await store?.completed();
    } catch (_) {
      _completed = null;
    } finally {
      _loaded = true;
      _loading = false;
      if (mounted) _schedule();
    }
  }

  void _advance() {
    if (_openingRequest) return;
    final app = ref.read(bookControllerProvider);
    final request = _openRequest(app);
    if (request != null) {
      _openingRequest = true;
      unawaited(
        request.whenComplete(() {
          _openingRequest = false;
          if (mounted) _schedule();
        }),
      );
      return;
    }

    if (_openingStage || _home?.isCurrent != true) return;
    final store = ref.read(startPagesStoreProvider);
    if (!_loaded) {
      if (!_loading) unawaited(_load(store));
      return;
    }
    final completed = _completed;
    if (completed != null) {
      for (final stage in StartPage.values) {
        // Someone with records already knows the app.
        if (stage == StartPage.tutorial && !app.personalBookUntouched) continue;
        if (!completed.contains(stage) && _offered.add(stage)) {
          unawaited(_openStage(store!, stage));
          return;
        }
      }
    }

    final backup = ref.read(cloudBackupProvider);
    final startedTour =
        completed != null && completed.length < StartPage.values.length;
    final shouldOfferSetup =
        ref.read(justSignedInProvider) || (startedTour && backup != null);
    if (_setupOpened ||
        !shouldOfferSetup ||
        (backup != null && backup.status != BackupStatus.saved) ||
        !app.personalBookUntouched ||
        app.transfer?.beforeSignIn != null) {
      return;
    }
    _setupOpened = true;
    unawaited(pushPage<void>(context, const SetupScreen()));
  }

  Future<void> _openStage(StartPagesStore store, StartPage stage) async {
    _openingStage = true;
    try {
      final finished = await pushPage<bool>(context, switch (stage) {
        StartPage.tutorial => const TutorialScreen(),
        StartPage.permissions => const PermissionsScreen(),
      });
      if (finished == true) {
        try {
          await store.finish(stage);
        } catch (_) {
          // This page has already been offered for the current session.
        }
      }
    } finally {
      _openingStage = false;
      if (mounted) _schedule();
    }
  }

  Future<void>? _openRequest(AppController app) {
    if (app.takeCaptureRequest() case final id?) {
      return openEntryForm(context, EntryKind.expense, captureId: id);
    }
    if (app.takeReminderRequest() case final reminder?) {
      return openReminder(context, app, reminder);
    }
    if (app.takeSharedStatement() case final file?) {
      if (app.together) app.setWorkspace('me');
      return pushPage<void>(context, ImportReview(file: file));
    }
    if (app.takeWidgetRequest() case final request?) {
      return _openFromWidget(app, request);
    }
    return switch (app.takeShortcutRequest()) {
      AppShortcut.expense => openEntryForm(context, EntryKind.expense),
      AppShortcut.income => openEntryForm(context, EntryKind.income),
      AppShortcut.transfer => openEntryForm(context, EntryKind.transfer),
      AppShortcut.shopping => pushPage<void>(
        context,
        const ListsScreen(initialType: ListType.shopping),
      ),
      null => null,
    };
  }

  /// Widgets show the private book, so it opens first.
  Future<void> _openFromWidget(AppController app, WidgetRequest request) {
    if (app.together) app.setWorkspace('me');
    return switch (request.page) {
      WidgetPage.expense => openEntryForm(context, EntryKind.expense),
      WidgetPage.income => openEntryForm(context, EntryKind.income),
      WidgetPage.category => openEntryForm(
        context,
        EntryKind.expense,
        category: request.value,
      ),
      WidgetPage.repeat => switch (app.lastExpense) {
        final last? => openRecordCopy(context, last),
        null => openEntryForm(context, EntryKind.expense),
      },
      WidgetPage.budgets => pushPage<void>(context, const BudgetsScreen()),
      WidgetPage.dues => pushPage<void>(context, const DuesScreen()),
      WidgetPage.shopping => pushPage<void>(
        context,
        app.listById(request.value) == null
            ? const ListsScreen(initialType: ListType.shopping)
            : ShoppingListScreen(listId: request.value),
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    // Recheck when a route above Home closes, including a sheet the user opened.
    _home = ModalRoute.of(context);
    ref.listen(bookStateProvider, (_, _) => _schedule());
    ref.listen(
      cloudBackupProvider.select((backup) => backup?.status),
      (_, _) => _schedule(),
    );
    _schedule();
    return widget.child;
  }
}
