import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'book_scope.dart';
import 'segmented.dart';

/// Personal/Together selector. Only exists while couple mode is linked.
class WorkspaceSwitch extends ConsumerWidget {
  const WorkspaceSwitch({super.key});
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (linked, workspace) = ref.watch(
      bookStateProvider.select(
        (book) => (book.controller.linked, book.controller.workspace),
      ),
    );
    if (!linked) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Segmented<String>(
          options: const {'me': 'Personal', 'together': 'Together'},
          value: workspace,
          onChanged: ref.read(bookControllerProvider).setWorkspace,
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}
