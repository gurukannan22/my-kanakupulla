part of 'home_screen.dart';

class _PromoCard extends StatelessWidget {
  const _PromoCard({required this.onAdd, required this.onClose});
  final VoidCallback onAdd, onClose;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: KCard(
      borderColor: K.border,
      padding: const EdgeInsets.fromLTRB(16, 14, 6, 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: IconSquare(
              Icons.verified_user_outlined,
              tone: K.blue,
              size: 40,
              radius: 10,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Keep track of warranties', style: K.title),
                const SizedBox(height: 4),
                Text(
                  'Save the purchase date and cover period so you know '
                  'what is still protected.',
                  style: K.small,
                ),
                const SizedBox(height: 2),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: onAdd,
                    child: const Text('Add warranty'),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            tooltip: 'Dismiss warranty tip',
            onPressed: onClose,
            icon: Icon(Icons.close_rounded, size: 20, color: K.muted),
          ),
        ],
      ),
    ),
  );
}
