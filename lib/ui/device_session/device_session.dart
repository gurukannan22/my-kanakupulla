import 'dart:async';
import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../common/app_language.dart';
import '../../application/app_controller.dart';
import '../../application/book_session.dart';
import '../../application/device_services.dart';
import '../../application/dues.dart';
import '../../application/home_widgets.dart';
import '../common/brand.dart';
import '../common/launch_access.dart';
import '../common/opening_view.dart';
import '../theme.dart';

class DeviceSession extends StatefulWidget {
  const DeviceSession({
    super.key,
    required this.openBook,
    required this.services,
    required this.builder,
    this.openingClock,
  });

  final Stopwatch? openingClock;
  final Future<OpenBook> Function() openBook;
  final DeviceServices services;
  final Widget Function(AppController) builder;

  @override
  State<DeviceSession> createState() => _DeviceSessionState();
}

class _DeviceSessionState extends State<DeviceSession>
    with WidgetsBindingObserver {
  late final BookSession session;
  AppController? get book => session.controller;
  bool _started = false;
  bool _retriedOpening = false;

  /// Changes from other devices arrive as they happen while the app is open.
  /// The timer finds any that were missed.
  Timer? _liveChecks;
  static const _liveCheckEvery = Duration(seconds: 15);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    session = BookSession(
      open: widget.openBook,
      onStatusChanged: _sessionChanged,
    );
    unawaited(session.load());
  }

  void _sessionChanged() {
    if (session.status == BookSessionStatus.ready && !_started) {
      _started = true;
      book!.addListener(_widgetsLater);
      locked = book!.lockEnabled;
      if (!locked) {
        unawaited(scanIfEnabled());
        _collectLaunchRequests();
        unawaited(_syncWidgets());
        book!.recordDueBills(DateTime.now());
        syncReminders();
        _startLiveChecks();
      }
    }
    setState(() {});
  }

  void _startLiveChecks() {
    _liveChecks?.cancel();
    if (book?.cloudBackup == null) return;
    book!.cloudBackup!.startLive();
    _liveChecks = Timer.periodic(_liveCheckEvery, (_) {
      unawaited(book?.cloudBackup?.sync(quiet: true));
    });
  }

  void _stopLiveChecks() {
    _liveChecks?.cancel();
    book?.cloudBackup?.stopLive();
  }

  @override
  void dispose() {
    _stopLiveChecks();
    // Another owner may sign in next; leave no payee names behind.
    _widgetTimer?.cancel();
    session.controller?.removeListener(_widgetsLater);
    widget.services.setCaptureHints((
      payees: const [],
      words: const {},
      top: const [],
    )).ignore();
    WidgetsBinding.instance.removeObserver(this);
    session.dispose();
    super.dispose();
  }

  bool locked = false, authenticating = false;
  String? lockError;

  Brightness _brightness(String? appearance) => switch (appearance) {
    'light' => Brightness.light,
    'dark' => Brightness.dark,
    _ => WidgetsBinding.instance.platformDispatcher.platformBrightness,
  };

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !locked) {
      book?.recordDueBills(DateTime.now());
      syncReminders();
      unawaited(scanIfEnabled());
      _collectLaunchRequests();
      unawaited(_syncWidgets());
      unawaited(book?.cloudBackup?.sync(quiet: true));
      _startLiveChecks();
    }
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      _stopLiveChecks();
      if (state == AppLifecycleState.paused) {
        unawaited(_sendCaptureHints());
        // A payment recorded just now must not be reminded about.
        syncReminders();
        unawaited(_syncWidgets());
      }
    }
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.inactive ||
            state == AppLifecycleState.hidden) &&
        book?.lockEnabled == true &&
        !authenticating) {
      _stopLiveChecks();
      setState(() => locked = true);
    }
  }

  Future<void> unlock() async {
    if (authenticating) return;
    authenticating = true;
    lockError = null;
    try {
      final ok = await widget.services.authenticate('Unlock Kanakupulla');
      if (mounted && ok) {
        setState(() {
          locked = false;
          lockError = null;
          _collectLaunchRequests();
        });
        book?.recordDueBills(DateTime.now());
        syncReminders();
        unawaited(scanIfEnabled());
        unawaited(_syncWidgets());
        unawaited(book?.cloudBackup?.sync(quiet: true));
        _startLiveChecks();
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => lockError = 'Device unlock unavailable. Check screen lock.',
        );
      }
    } finally {
      authenticating = false;
    }
  }

  /// Reminders are a convenience, so a failure must not disturb opening.
  void syncReminders() {
    final current = book;
    if (current == null) return;
    widget.services
        .syncReminders(current.reminderItems(DateTime.now()))
        .ignore();
  }

  Future<void> scanIfEnabled() async {
    final current = book;
    if (locked || current == null || !current.autoSms) return;
    try {
      final lines = await widget.services.readSms(askPermission: false);
      if (mounted && !locked && current.autoSms) {
        current.setSmsReview(true, lines);
      }
    } catch (_) {
      /* Manual review remains available. */
    }
  }

  Future<void>? _firstLaunchChecks;
  bool _draining = false;

  void _collectLaunchRequests() {
    if (book == null) return;
    final checks = [
      _openShortcut(),
      _openReminder(),
      _openWidget(),
      _openSharedStatement(),
      _drainCaptures(),
    ];
    // Only the coordinator observes the first round. Every resume starts its
    // own checks, even if a previous platform call has not answered.
    _firstLaunchChecks ??= Future.wait<void>(checks);
  }

  /// Lets the payment pop-up suggest a category while the app is closed.
  Future<void> _sendCaptureHints() async {
    final current = book;
    if (current == null) return;
    try {
      await widget.services.setCaptureHints(current.captureHints());
    } catch (_) {
      /* The prompt still works without a suggestion. */
    }
  }

  /// Opens what was chosen by holding the app icon, once the app is unlocked.
  Future<void> _openShortcut() async {
    final current = book;
    if (locked || current == null) return;
    try {
      final shortcut = await widget.services.takeShortcut();
      if (shortcut != null && identical(book, current)) {
        current.requestShortcut(shortcut);
      }
    } catch (_) {
      /* The app still opens as usual. */
    }
  }

  late final _widgets = HomeWidgets(widget.services);
  Timer? _widgetTimer;

  /// The home screen widgets follow each change, a moment later so a run of
  /// changes is drawn once.
  void _widgetsLater() {
    _widgetTimer?.cancel();
    _widgetTimer = Timer(const Duration(seconds: 1), () {
      unawaited(_syncWidgets());
    });
  }

  Future<void> _syncWidgets() async {
    final current = book;
    if (locked || !mounted || current == null) return;
    try {
      await _widgets.sync(current);
    } catch (_) {
      /* The widgets keep what they showed. */
    }
  }

  /// Opens what was tapped on a widget, once the app is unlocked.
  Future<void> _openWidget() async {
    final current = book;
    if (locked || current == null) return;
    try {
      final request = await widget.services.takeWidgetRequest();
      if (request != null && identical(book, current)) {
        current.requestWidget(request);
      }
    } catch (_) {
      /* The app still opens as usual. */
    }
  }

  /// Opens the payment whose reminder was tapped, once the app is unlocked.
  Future<void> _openReminder() async {
    final current = book;
    if (locked || current == null) return;
    try {
      final reminder = await widget.services.takeOpenedReminder();
      if (reminder != null && identical(book, current)) {
        current.requestReminder(reminder);
      }
    } catch (_) {
      /* The app still opens as usual. */
    }
  }

  /// Opens a statement shared from another app, once the app is unlocked.
  Future<void> _openSharedStatement() async {
    final current = book;
    if (locked || current == null) return;
    try {
      final file = await widget.services.takeSharedStatement();
      if (file != null && identical(book, current)) {
        current.requestSharedStatement(file);
      }
    } on ImportUnavailable {
      if (identical(book, current)) {
        current.requestSharedStatement((name: '', bytes: Uint8List(0)));
      }
    } catch (_) {
      /* The app still opens as usual. */
    }
  }

  /// Moves payment messages kept by the Android receivers into the capture
  /// queue. Waits while the app is locked so nothing is read before unlock.
  Future<void> _drainCaptures() async {
    final current = book;
    if (locked || current == null || _draining) return;
    _draining = true;
    try {
      final messages = await widget.services.drainCapturedMessages();
      final choices = await widget.services.takeCaptureChoices();
      final opened = await widget.services.takeOpenedCapture();
      if (!identical(book, current)) return;
      if (messages.isNotEmpty) current.ingestCapturedMessages(messages);
      if (choices.isNotEmpty) current.applyCaptureChoices(choices);
      if (opened != null) current.requestCaptureFromPrompt(opened);
      current.autoSaveCaptures();
      unawaited(_sendCaptureHints());
    } catch (_) {
      /* The prompt is a convenience; manual entry remains available. */
    } finally {
      _draining = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = book;
    final failed = session.status == BookSessionStatus.openFailed;
    final writeFailed = session.status == BookSessionStatus.saveFailed;
    final theme = buildTheme(_brightness(current?.appearance));
    if (current == null || session.status == BookSessionStatus.saveFailed) {
      return MaterialApp(
        locale: appLocale,
        supportedLocales: appLocales,
        localizationsDelegates: appLocalizations,
        debugShowCheckedModeBanner: false,
        theme: theme,
        home: failed || writeFailed
            ? Scaffold(
                body: SafeArea(
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: SingleChildScrollView(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const BrandIcon(size: 56),
                            const SizedBox(height: 16),
                            Text(
                              writeFailed
                                  ? 'Your latest change could not be saved.'
                                  : 'Your records could not be opened.',
                              textAlign: TextAlign.center,
                            ),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: writeFailed
                                  ? session.save
                                  : () {
                                      _retriedOpening = true;
                                      session.load();
                                    },
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              )
            : OpeningView(clock: _retriedOpening ? null : widget.openingClock),
      );
    }
    final child = widget.builder(current);
    return Stack(
      textDirection: TextDirection.ltr,
      children: [
        ExcludeSemantics(
          excluding: locked,
          child: ExcludeFocus(
            excluding: locked,
            child: Offstage(
              offstage: locked,
              child: LaunchAccess(
                unlocked: !locked,
                firstChecks: _firstLaunchChecks,
                child: child,
              ),
            ),
          ),
        ),
        if (locked)
          Positioned.fill(
            child: MaterialApp(
              locale: appLocale,
              supportedLocales: appLocales,
              localizationsDelegates: appLocalizations,
              debugShowCheckedModeBanner: false,
              theme: theme,
              home: Scaffold(
                body: SafeArea(
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const BrandIcon(size: 68),
                          const SizedBox(height: 16),
                          const Brand(
                            iconSize: 24,
                            centered: true,
                            tile: false,
                          ),
                          const SizedBox(height: 24),
                          FilledButton.icon(
                            onPressed: unlock,
                            icon: const Icon(Icons.lock_open_rounded),
                            label: const Text('Unlock Kanakupulla'),
                          ),
                          if (lockError != null) ...[
                            const SizedBox(height: 12),
                            Text(lockError!, textAlign: TextAlign.center),
                          ],
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
