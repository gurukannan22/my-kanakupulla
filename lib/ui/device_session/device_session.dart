import 'dart:async';

import 'package:flutter/material.dart';

import '../../application/app_controller.dart';
import '../../application/book_session.dart';
import '../../application/device_services.dart';

class DeviceSession extends StatefulWidget {
  const DeviceSession({
    super.key,
    required this.openBook,
    required this.services,
    required this.builder,
  });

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
      locked = book!.lockEnabled;
      if (!locked) {
        unawaited(scanIfEnabled());
        book!.recordDueBills(DateTime.now());
      }
    }
    setState(() {});
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    session.dispose();
    super.dispose();
  }

  bool locked = false, authenticating = false;
  String? lockError;
  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !locked) {
      book?.recordDueBills(DateTime.now());
      unawaited(scanIfEnabled());
    }
    if ((state == AppLifecycleState.paused ||
            state == AppLifecycleState.inactive ||
            state == AppLifecycleState.hidden) &&
        book?.lockEnabled == true &&
        !authenticating) {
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
        });
        book?.recordDueBills(DateTime.now());
        unawaited(scanIfEnabled());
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

  @override
  Widget build(BuildContext context) {
    final current = book;
    final failed = session.status == BookSessionStatus.openFailed;
    final writeFailed = session.status == BookSessionStatus.saveFailed;
    if (current == null || session.status == BookSessionStatus.saveFailed) {
      return MaterialApp(
        debugShowCheckedModeBanner: false,
        home: Scaffold(
          body: Center(
            child: failed || writeFailed
                ? Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        writeFailed
                            ? 'Your latest change could not be saved.'
                            : 'Your records could not be opened.',
                      ),
                      TextButton(
                        onPressed: writeFailed ? session.save : session.load,
                        child: const Text('Retry'),
                      ),
                    ],
                  )
                : const CircularProgressIndicator(),
          ),
        ),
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
            child: Offstage(offstage: locked, child: child),
          ),
        ),
        if (locked)
          Positioned.fill(
            child: MaterialApp(
              debugShowCheckedModeBanner: false,
              home: Scaffold(
                body: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      FilledButton(
                        onPressed: unlock,
                        child: const Text('Unlock Kanakupulla'),
                      ),
                      if (lockError != null) ...[
                        const SizedBox(height: 12),
                        Text(lockError!),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
