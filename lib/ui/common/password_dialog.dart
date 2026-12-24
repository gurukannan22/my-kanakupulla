import 'package:flutter/material.dart';

import '../theme.dart';
import 'control_animation.dart';
import 'dialog_actions.dart';

/// Asks for a file's password. Null when cancelled.
Future<String?> askFilePassword(
  BuildContext context, {
  required String title,
  required String message,
  required String action,
  bool optional = false,
  String? error,
}) => showSnappyDialog<String>(
  context: context,
  builder: (_) => _PasswordDialog(
    title: title,
    message: message,
    action: action,
    optional: optional,
    error: error,
  ),
);

class _PasswordDialog extends StatefulWidget {
  const _PasswordDialog({
    required this.title,
    required this.message,
    required this.action,
    required this.optional,
    required this.error,
  });
  final String? error;
  final String title, message, action;
  final bool optional;

  @override
  State<_PasswordDialog> createState() => _PasswordDialogState();
}

class _PasswordDialogState extends State<_PasswordDialog> {
  final _password = TextEditingController();
  bool _hidden = true;
  late String? _error = widget.error;

  @override
  void dispose() {
    _password.dispose();
    super.dispose();
  }

  void _done() {
    if (!widget.optional && _password.text.isEmpty) {
      setState(() => _error = 'Enter the password');
      return;
    }
    Navigator.pop(context, _password.text);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.title),
    content: SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(widget.message),
          const SizedBox(height: K.s4),
          TextField(
            controller: _password,
            obscureText: _hidden,
            autocorrect: false,
            enableSuggestions: false,
            onSubmitted: (_) => _done(),
            decoration: InputDecoration(
              labelText: widget.optional ? 'Password (optional)' : 'Password',
              errorText: _error,
              suffixIcon: IconButton(
                tooltip: _hidden ? 'Show password' : 'Hide password',
                onPressed: () => setState(() => _hidden = !_hidden),
                icon: Icon(
                  _hidden
                      ? Icons.visibility_outlined
                      : Icons.visibility_off_outlined,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    actions: [
      DialogActions(
        children: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Cancel'),
          ),
          FilledButton(onPressed: _done, child: Text(widget.action)),
        ],
      ),
    ],
  );
}
