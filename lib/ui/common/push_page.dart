import 'package:flutter/material.dart';

import 'control_animation.dart';
import 'page_tint.dart';

Future<T?> pushPage<T>(
  BuildContext context,
  Widget page, {
  bool fullscreenDialog = false,
}) => Navigator.of(context).push<T>(
  SnappyPageRoute<T>(
    fullscreenDialog: fullscreenDialog,
    tint: PageTint.read(context),
    reducedMotion: MediaQuery.disableAnimationsOf(context),
    builder: (_) => page,
  ),
);
