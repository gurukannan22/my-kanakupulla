import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme.dart';
import 'book_scope.dart';

class DemoFooter extends ConsumerWidget {
  const DemoFooter({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) =>
      ref.watch(bookControllerProvider).local
      ? const SizedBox.shrink()
      : Text('Demo data', style: K.small, textAlign: TextAlign.center);
}
