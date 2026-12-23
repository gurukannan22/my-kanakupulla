import 'package:flutter/material.dart';

import '../theme.dart';
import 'page_heading.dart';
import 'control_animation.dart';

bool validateVisibleFields(GlobalKey<FormState> key) {
  final invalid = key.currentState!.validateGranularly();
  if (invalid.isEmpty) return true;
  final first = invalid.first;
  WidgetsBinding.instance.addPostFrameCallback((_) {
    if (first.mounted) {
      Scrollable.ensureVisible(first.context, alignment: 0.15);
    }
  });
  return false;
}

/// Asks before typed text is lost. True when the person chose to leave.
Future<bool> confirmDiscard(BuildContext context) async =>
    await showSnappyDialog<bool>(
      context: context,
      builder: (dialog) => AlertDialog(
        title: const Text('Discard changes?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialog, false),
            child: const Text('Keep editing'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(dialog, true),
            child: const Text('Discard changes'),
          ),
        ],
      ),
    ) ??
    false;

class FormPage extends StatelessWidget {
  const FormPage({
    super.key,
    required this.formKey,
    required this.eyebrow,
    required this.title,
    required this.subtitle,
    required this.saveLabel,
    required this.onSave,
    required this.children,
    this.hasEdits = false,
    this.onChanged,
  });
  final GlobalKey<FormState> formKey;
  final String title, saveLabel;
  final String? eyebrow, subtitle;
  final VoidCallback onSave;
  final bool hasEdits;
  final VoidCallback? onChanged;

  Future<void> _confirmDiscard(BuildContext context) async {
    if (ModalRoute.of(context)?.isCurrent != true) return;
    if (await confirmDiscard(context) && context.mounted) {
      Navigator.pop(context);
    }
  }

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      backgroundColor: K.canvas,
      surfaceTintColor: Colors.transparent,
      leading: IconButton(
        tooltip: 'Close',
        icon: const Icon(Icons.close_rounded),
        onPressed: () =>
            hasEdits ? _confirmDiscard(context) : Navigator.pop(context),
      ),
    ),
    body: Form(
      key: formKey,
      canPop: !hasEdits,
      onChanged: onChanged,
      onPopInvokedWithResult: (popped, _) {
        if (!popped && hasEdits) _confirmDiscard(context);
      },
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              padding: const EdgeInsets.fromLTRB(20, 4, 20, 24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PageHeading(
                    eyebrow: eyebrow,
                    title: title,
                    subtitle: subtitle,
                  ),
                  const SizedBox(height: 22),
                  ...children,
                ],
              ),
            ),
          ),
        ],
      ),
    ),
    // The save bar lives in the bottom slot so floating snackbars rise above
    // it instead of covering it; the keyboard inset keeps it reachable.
    bottomNavigationBar: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Divider(height: 1),
          SafeArea(
            top: false,
            minimum: const EdgeInsets.fromLTRB(20, 8, 20, 10),
            child: FilledButton(onPressed: onSave, child: Text(saveLabel)),
          ),
        ],
      ),
    ),
  );
}
