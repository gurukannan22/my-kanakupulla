part of 'entry_form_screen.dart';

/// Owns its text controller so it is disposed only after the dialog's exit
/// animation finishes, not while the closing TextField still listens to it.
class _CategoryDialog extends StatefulWidget {
  const _CategoryDialog({required this.initial, required this.used});
  final String initial;
  final List<String> used;
  @override
  State<_CategoryDialog> createState() => _CategoryDialogState();
}

class _CategoryDialogState extends State<_CategoryDialog> {
  late final _controller = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Category'),
    scrollable: true,
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: _controller,
          autofocus: widget.used.isEmpty,
          textCapitalization: TextCapitalization.sentences,
          decoration: const InputDecoration(labelText: 'Category name'),
          onSubmitted: (v) => Navigator.pop(context, v),
        ),
        if (widget.used.isNotEmpty) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final c in widget.used)
                ActionChip(
                  label: Text(c),
                  onPressed: () => Navigator.pop(context, c),
                ),
            ],
          ),
        ],
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text),
        child: const Text('Done'),
      ),
    ],
  );
}
