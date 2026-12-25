import 'package:flutter/material.dart';

import '../theme.dart';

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

/// Says that a record was saved, with a way to open it and, when [undo] is
/// given, to take it back.
void showSaved(
  ScaffoldMessengerState messenger,
  String message, {
  required VoidCallback view,
  VoidCallback? undo,
}) => showWithActions(messenger, message, {'View': view, 'Undo': ?undo});

/// Says what happened with one or two things to do next, by their labels.
void showWithActions(
  ScaffoldMessengerState messenger,
  String message,
  Map<String, VoidCallback> actions, {
  bool error = false,
}) {
  Widget button(String label, VoidCallback onPressed) => TextButton(
    style: TextButton.styleFrom(
      foregroundColor: K.onTint,
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(horizontal: K.s3),
    ),
    onPressed: () {
      messenger.hideCurrentSnackBar();
      onPressed();
    },
    child: Text(label),
  );
  messenger
    ..removeCurrentSnackBar()
    ..showSnackBar(
      SnackBar(
        padding: const EdgeInsets.only(left: K.s4, right: K.s1),
        duration: Duration(seconds: error ? 10 : 6),
        persist: false,
        // The buttons go under the message when large text needs the room.
        content: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: K.s3),
              child: error
                  ? Row(
                      children: [
                        // The snackbar has a dark background in both themes.
                        const Icon(
                          Icons.error_outline_rounded,
                          color: Color(0xffff8a80),
                          size: 20,
                        ),
                        const SizedBox(width: K.s2),
                        Expanded(child: Text(message)),
                      ],
                    )
                  : Text(message),
            ),
            if (actions.isNotEmpty)
              Wrap(
                children: [
                  for (final MapEntry(:key, :value) in actions.entries)
                    button(key, value),
                ],
              ),
          ],
        ),
      ),
    );
}
