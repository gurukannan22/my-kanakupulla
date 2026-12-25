import 'package:flutter/material.dart';

import 'bootstrap/bootstrap.dart';
import 'ui/common/opening_view.dart';
import 'ui/screens/sign_in/sign_in_app.dart';
import 'ui/theme.dart';

export 'bootstrap/bootstrap.dart' show openKanakupulla;
export 'ui/finance_app/finance_app.dart' show FinanceApp;
export 'ui/shell/shell.dart' show Shell;

Future<void> main() async {
  final binding = WidgetsFlutterBinding.ensureInitialized();
  final clock = Stopwatch()..start();
  final app = openKanakupulla(openingClock: clock);
  // Android keeps its splash up until the same logo is ready here.
  binding.deferFirstFrame();
  loadOpeningLogo().whenComplete(binding.allowFirstFrame).ignore();
  runApp(
    FutureBuilder<Widget>(
      future: app,
      builder: (context, snapshot) {
        if (snapshot.hasError) return StartProblem(retry: openKanakupulla);
        return snapshot.data ??
            MaterialApp(
              debugShowCheckedModeBanner: false,
              theme: buildTheme(),
              home: OpeningView(clock: clock),
            );
      },
    ),
  );
}
