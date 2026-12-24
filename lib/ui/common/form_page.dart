import 'package:flutter/material.dart';

import '../theme.dart';
import 'control_animation.dart';
import 'header_block.dart';
import 'sub_page.dart';
import 'thumb_bar.dart';
import 'dialog_actions.dart';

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
          DialogActions(
            children: [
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
        ],
      ),
    ) ??
    false;

class FormPage extends StatelessWidget {
  const FormPage({
    super.key,
    required this.formKey,
    required this.title,
    required this.subtitle,
    required this.saveLabel,
    required this.onSave,
    required this.children,
    this.hasEdits = false,
    this.onChanged,
    this.actions,
    this.hero,
    this.error = '',
  });

  /// What stopped the last save, shown right above the save button.
  final String error;

  /// A choice at the top, on the coloured header.
  final Widget? hero;

  /// Delete, out of thumb reach.
  final List<Widget>? actions;
  final GlobalKey<FormState> formKey;
  final String title, saveLabel;
  final String? subtitle;
  final VoidCallback? onSave;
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
      title: PageTitle(title),
      actions: actions,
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
              padding: const EdgeInsets.only(bottom: 24),
              // Drawn once, then only moved as the keyboard resizes the page.
              child: RepaintBoundary(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (subtitle != null || hero != null)
                      HeaderBlock(
                        child: hero ?? Text(subtitle!, style: K.headerNote),
                      ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(K.pad, 18, K.pad, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: children,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    ),
    // The save bar lives in the bottom slot so floating snackbars rise above
    // it instead of covering it; the keyboard inset keeps it reachable.
    bottomNavigationBar: SaveBar(
      label: saveLabel,
      onSave: onSave,
      error: error,
    ),
  );
}
