import 'package:flutter/material.dart';

import 'app_scope.dart';
import 'segmented.dart';

/// Personal/Together selector. Only exists while couple mode is linked.
class WorkspaceSwitch extends StatelessWidget {
  const WorkspaceSwitch({super.key});
  @override
  Widget build(BuildContext context) {
    final app = AppScope.of(context);
    if (!app.linked) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Segmented<String>(
          options: const {'me': 'Personal', 'together': 'Together'},
          value: app.workspace,
          onChanged: app.setWorkspace,
        ),
        const SizedBox(height: 18),
      ],
    );
  }
}
