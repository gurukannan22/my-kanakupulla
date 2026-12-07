part of 'couple_mode_screen.dart';

class _Solo extends ConsumerWidget {
  const _Solo();

  Future<void> _enterCode(BuildContext context, WidgetRef ref) async {
    final app = ref.read(bookControllerProvider);
    final result = await showDialog<JoinResult>(
      context: context,
      builder: (context) => const _EnterCodeDialog(),
    );
    if (result == null || !context.mounted) return;
    if (result case Joined(:final partnerName)) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('You and $partnerName are now linked.')),
      );
    }
    app.setWorkspace('me');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        FilledButton.icon(
          onPressed: app.generateCode,
          icon: const Icon(Icons.qr_code_2_rounded, size: 20),
          label: const Text('Generate a code'),
        ),
        const SizedBox(height: 10),
        OutlinedButton.icon(
          onPressed: () => _enterCode(context, ref),
          icon: const Icon(Icons.keyboard_outlined, size: 20),
          label: const Text("Enter partner's code"),
        ),
        const SizedBox(height: 26),
        const _HowItWorks(),
      ],
    );
  }
}
