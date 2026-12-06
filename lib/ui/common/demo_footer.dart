import 'package:flutter/material.dart';

import '../theme.dart';
import 'app_scope.dart';

class DemoFooter extends StatelessWidget {
  const DemoFooter({super.key});
  @override
  Widget build(BuildContext context) => AppScope.of(context).local
      ? const SizedBox.shrink()
      : Text('Demo data', style: K.small, textAlign: TextAlign.center);
}
