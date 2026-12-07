part of 'couple_mode_screen.dart';

class _Inviting extends ConsumerWidget {
  const _Inviting();
  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final link = app.link;
    final code = link.code;
    if (code == null) return const SizedBox.shrink();
    final expires = link.expiresAt!;
    final time =
        '${expires.hour.toString().padLeft(2, '0')}:'
        '${expires.minute.toString().padLeft(2, '0')}';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KCard(
          color: K.sageBg,
          borderColor: K.border,
          padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 18),
          child: Column(
            children: [
              const Eyebrow('Your pairing code'),
              const SizedBox(height: 12),
              SelectableText(
                formatPairingCode(code),
                style: K.h1.copyWith(
                  fontSize: 36,
                  letterSpacing: 6,
                  color: K.green,
                ),
              ),
              const SizedBox(height: 8),
              Text('Expires at $time · works once', style: K.small),
              const SizedBox(height: 14),
              TextButton.icon(
                onPressed: () {
                  Clipboard.setData(
                    ClipboardData(text: formatPairingCode(code)),
                  );
                  ScaffoldMessenger.of(
                    context,
                  ).showSnackBar(const SnackBar(content: Text('Code copied')));
                },
                icon: const Icon(Icons.copy_rounded, size: 18),
                label: const Text('Copy code'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Notice(
          'Waiting for your partner. Share the code in person or on a call — '
          'anyone with it can link to you until it expires.',
          tone: K.noticeWarn,
        ),
        const SizedBox(height: 16),
        OutlinedButton(
          onPressed: app.cancelInvite,
          child: const Text('Cancel code'),
        ),
        const SizedBox(height: 22),
        MenuGroup(
          title: 'Demo only',
          children: [
            MenuRow(
              icon: Icons.science_outlined,
              tone: K.sand,
              title: 'Simulate partner joining (demo)',
              subtitle: 'This preview cannot reach a second phone',
              onTap: app.simulatePartnerJoined,
            ),
          ],
        ),
      ],
    );
  }
}
