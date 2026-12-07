part of 'couple_mode_screen.dart';

class _Linked extends ConsumerWidget {
  const _Linked();

  Future<void> _leave(BuildContext context, WidgetRef ref) async {
    final app = ref.read(bookControllerProvider);
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Leave couple mode?', style: K.h3),
        content: Text('Together will close for both partners.', style: K.body),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Stay linked'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: K.destructive),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Leave'),
          ),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    app.leaveCoupleMode();
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('You left couple mode.')));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final link = app.link;
    final since = link.linkedAt!;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        KCard(
          child: Row(
            children: [
              _Avatar(
                app.profileName.trim().isNotEmpty
                    ? app.profileName.trim()[0].toUpperCase()
                    : '?',
                K.sage,
              ),
              Transform.translate(
                offset: const Offset(-8, 0),
                child: _Avatar(
                  (link.partnerName ?? '').trim().isNotEmpty
                      ? link.partnerName!.trim()[0].toUpperCase()
                      : 'P',
                  K.lilac,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('You & ${link.partnerName}', style: K.title),
                    Text(
                      'Linked since ${dayMonth(since)} ${since.year}',
                      style: K.small,
                    ),
                  ],
                ),
              ),
              const KBadge('Linked', icon: Icons.check_rounded),
            ],
          ),
        ),
        const SizedBox(height: 18),
        MenuGroup(
          title: 'What is shared',
          children: [
            const MenuRow(
              icon: Icons.group_outlined,
              title: 'Together space',
              subtitle: 'Joint account, shared expenses and shared goals',
            ),
            MenuRow(
              icon: Icons.handshake_outlined,
              tone: K.peach,
              title: 'Shared expenses',
              subtitle: 'Who paid, who owes',
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute(builder: (_) => const SharedExpensesScreen()),
              ),
            ),
          ],
        ),
        const SizedBox(height: 22),
        OutlinedButton.icon(
          onPressed: () => _leave(context, ref),
          style: OutlinedButton.styleFrom(foregroundColor: K.destructive),
          icon: const Icon(Icons.logout_rounded, size: 18),
          label: const Text('Leave couple mode'),
        ),
        const SizedBox(height: 8),
        Text(
          'Leaving needs no approval from your partner.',
          style: K.small,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}
