import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme.dart';

/// Shared compact app bar with a quiet hairline separator.
PreferredSizeWidget glassAppBar({
  Widget? title,
  List<Widget>? actions,
  PreferredSizeWidget? bottom,
  double titleSpacing = NavigationToolbar.kMiddleSpacing,
}) => AppBar(
  backgroundColor: K.canvas,
  surfaceTintColor: Colors.transparent,
  systemOverlayStyle: K.light
      ? SystemUiOverlayStyle.dark
      : SystemUiOverlayStyle.light,
  titleSpacing: titleSpacing,
  title: title,
  actions: actions,
  bottom: bottom,
  flexibleSpace: DecoratedBox(
    decoration: BoxDecoration(
      color: K.canvas,
      border: Border(bottom: BorderSide(color: K.divider, width: .5)),
    ),
  ),
);
