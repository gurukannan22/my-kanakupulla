import 'package:flutter/material.dart';

import 'bootstrap/bootstrap.dart';

export 'bootstrap/bootstrap.dart' show openKanakupulla;
export 'ui/finance_app.dart' show FinanceApp;
export 'ui/shell.dart' show Shell;

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(await openKanakupulla());
}
