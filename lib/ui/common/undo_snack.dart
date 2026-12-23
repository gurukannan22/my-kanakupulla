import 'package:flutter/material.dart';

/// Says what just happened and offers to take it back for a few seconds.
void showUndo(
  ScaffoldMessengerState messenger,
  String message,
  VoidCallback undo,
) => messenger
  ..removeCurrentSnackBar()
  ..showSnackBar(
    SnackBar(
      content: Text(message),
      duration: const Duration(seconds: 6),
      persist: false,
      action: SnackBarAction(label: 'Undo', onPressed: undo),
    ),
  );
