part of 'couple_mode_screen.dart';

class _EnterCodeDialog extends ConsumerStatefulWidget {
  const _EnterCodeDialog();
  @override
  ConsumerState<_EnterCodeDialog> createState() => _EnterCodeDialogState();
}

class _EnterCodeDialogState extends ConsumerState<_EnterCodeDialog> {
  final _controller = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final r = ref.read(bookControllerProvider).joinWithCode(_controller.text);
    switch (r) {
      case Joined():
        Navigator.pop(context, r);
      case JoinRejected(:final reason):
        setState(() => _error = reason);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    scrollable: true,
    insetPadding: const EdgeInsets.symmetric(horizontal: 18, vertical: 20),
    title: Text("Enter partner's code", style: K.h3),
    content: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Joining shares only what either of you adds to Together.',
          style: K.body,
        ),
        const SizedBox(height: 14),
        TextField(
          controller: _controller,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          inputFormatters: [LengthLimitingTextInputFormatter(7)],
          style: K.h3.copyWith(letterSpacing: 3),
          decoration: InputDecoration(
            labelText: 'Pairing code',
            hintText: 'ABC-234',
            errorText: _error,
            errorMaxLines: 3,
          ),
          onSubmitted: (_) => _submit(),
        ),
      ],
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Join')),
    ],
  );
}
