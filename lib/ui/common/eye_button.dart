import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../theme.dart';
import 'book_scope.dart';
import 'control_animation.dart';

/// Shows or hides every amount in the app, from the coloured header.
class EyeButton extends ConsumerWidget {
  const EyeButton({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    return IconButton(
      tooltip: app.showBalance ? 'Hide balances' : 'Show balances',
      color: K.onTint,
      onPressed: () {
        HapticFeedback.selectionClick();
        app.toggleBalance();
      },
      icon: SnappySwitcher(
        child: Icon(
          app.showBalance
              ? Icons.visibility_outlined
              : Icons.visibility_off_outlined,
          key: ValueKey(app.showBalance),
        ),
      ),
    );
  }
}
