import 'dart:async';

import 'package:finance_app/application/auth_service.dart';
import 'package:finance_app/application/book_session.dart';
import 'package:finance_app/data/local_book.dart';
import 'package:finance_app/data/platform_device_services.dart';
import 'package:finance_app/ui/common/control_animation.dart';
import 'package:finance_app/ui/common/opening_view.dart';
import 'package:finance_app/ui/device_session/device_session.dart';
import 'package:finance_app/ui/screens/sign_in/sign_in_screen.dart';
import 'package:finance_app/ui/theme.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'auth_test.dart' show FakeAuth;

class _SlowAuth extends FakeAuth {
  final response = Completer<bool>();
  int taps = 0;

  @override
  Future<bool> signInWithGoogle() {
    taps++;
    return response.future;
  }
}

Widget _session(Future<OpenBook> Function() open) => DeviceSession(
  openBook: open,
  services: const PlatformDeviceServices(),
  builder: (_) => const MaterialApp(home: Scaffold(body: Text('Book ready'))),
);

OpenBook _book() => OpenBook(
  controller: decodeBook(null, 'Owner'),
  save: (_) async {},
  close: () async {},
);

Widget _signIn(AuthService auth, {bool reduce = false, double scale = 1}) =>
    MaterialApp(
      theme: buildTheme(),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          disableAnimations: reduce,
          textScaler: TextScaler.linear(scale),
        ),
        child: child!,
      ),
      home: SignInScreen(auth: auth),
    );

/// A ready book replaces the opening view mid-animation.
Future<void> _opensMidAnimation(WidgetTester tester) async {
  final result = Completer<OpenBook>();
  await tester.pumpWidget(_session(() => result.future));
  await tester.pump(kFastDuration);
  expect(find.byType(OpeningView), findsOneWidget);
  expect(find.byType(CircularProgressIndicator), findsNothing);
  result.complete(_book());
  await tester.pump();
  expect(find.text('Book ready'), findsOneWidget);
  expect(find.byType(OpeningView), findsNothing);
}

/// Spinner starts at 600 ms and Retry can open the book.
Future<void> _spinnerThenRetry(WidgetTester tester) async {
  final result = Completer<OpenBook>();
  var attempts = 0;
  await tester.pumpWidget(
    _session(() async {
      if (attempts++ == 0) return result.future;
      return _book();
    }),
  );
  await tester.pump(const Duration(milliseconds: 599));
  expect(find.byType(CircularProgressIndicator), findsNothing);
  await tester.pump(const Duration(milliseconds: 1));
  expect(find.byType(CircularProgressIndicator), findsOneWidget);
  result.completeError(StateError('offline'));
  await tester.pumpAndSettle();
  expect(find.text('Your records could not be opened.'), findsOneWidget);
  await tester.tap(find.text('Retry'));
  await tester.pumpAndSettle();
  expect(find.text('Book ready'), findsOneWidget);
}

/// A failed save still offers Retry.
Future<void> _retryAfterFailedSave(WidgetTester tester) async {
  final book = _book();
  var attempts = 0;
  await tester.pumpWidget(
    _session(
      () async => OpenBook(
        controller: book.controller,
        close: book.close,
        save: (_) async {
          if (attempts++ == 0) {
            throw StateError('storage temporarily unavailable');
          }
        },
      ),
    ),
  );
  await tester.pumpAndSettle();
  book.controller.setLock(true);
  await tester.pumpAndSettle();
  expect(find.text('Your latest change could not be saved.'), findsOneWidget);
  await tester.tap(find.text('Retry'));
  await tester.pumpAndSettle();
  expect(find.text('Book ready'), findsOneWidget);
  expect(attempts, 2);
}

void main() {
  setUp(() => kUseGoogleFonts = false);

  // One test, because BookSession queues opens for the whole app and that queue
  // cannot carry over from one widget test's clock to the next.
  testWidgets(
    'the opening view gives way to the book, Retry or a failed save',
    (tester) async {
      await _opensMidAnimation(tester);
      await tester.pumpWidget(const SizedBox());
      await _spinnerThenRetry(tester);
      await tester.pumpWidget(const SizedBox());
      await _retryAfterFailedSave(tester);
    },
  );

  testWidgets('first-frame sign-in stays in place and the fan plays once', (
    tester,
  ) async {
    final auth = _SlowAuth();
    await tester.pumpWidget(_signIn(auth));
    final button = find.byType(OutlinedButton);
    final rightCard = find.ancestor(
      of: find.byIcon(Icons.trending_up_rounded),
      matching: find.byType(Positioned),
    );
    double? cardLeft() => tester
        .widgetList<Positioned>(rightCard)
        .firstWhere((positioned) => positioned.child is Transform)
        .left;
    final stacked = cardLeft();
    final rect = tester.getRect(button);
    await tester.tap(find.text('Continue with Google'));
    await tester.pump();
    expect(auth.taps, 1);
    expect(find.text('Signing in…'), findsOneWidget);
    expect(tester.getRect(button), rect);
    await tester.pump(kRevealDuration + kMeterDuration);
    final spread = cardLeft();
    expect(spread, greaterThan(stacked!));
    auth.response.completeError(StateError('offline'));
    await tester.pump();
    expect(find.textContaining('Could not sign in'), findsOneWidget);
    expect(cardLeft(), spread);
    await tester.pumpWidget(_signIn(auth, scale: 1.2));
    expect(cardLeft(), spread);
  });

  testWidgets('Reduce Motion shows both screens finished on the first frame', (
    tester,
  ) async {
    final auth = FakeAuth();
    await tester.pumpWidget(_signIn(auth, reduce: true));
    expect(
      tester
          .widget<FadeTransition>(
            find
                .ancestor(
                  of: find.text('Welcome'),
                  matching: find.byType(FadeTransition),
                )
                .last,
          )
          .opacity
          .value,
      1,
    );
    await tester.pumpWidget(
      MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(disableAnimations: true),
          child: child!,
        ),
        home: const OpeningView(),
      ),
    );
    expect(
      tester
          .widget<FadeTransition>(find.byType(FadeTransition).last)
          .opacity
          .value,
      1,
    );
    await tester.pump(kRevealDuration + kMeterDuration);
    expect(find.text('Opening…'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('sign-in is usable at 200% on a small screen', (tester) async {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(_signIn(FakeAuth(), reduce: true, scale: 2));
    expect(find.text('Continue with Google').hitTestable(), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('the opening logo is ready before the first frame', (
    tester,
  ) async {
    await tester.runAsync(loadOpeningLogo);
    await tester.pumpWidget(const MaterialApp(home: OpeningView()));
    expect(tester.widget<RawImage>(find.byType(RawImage)).image, isNotNull);
  });
}
