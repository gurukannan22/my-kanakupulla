part of 'home_screen.dart';

/// Tinted, tappable notice for something on Home that needs the owner's
/// attention, so it stands apart from the sections below it.
class _ActionNotice extends StatelessWidget {
  const _ActionNotice({
    required this.tone,
    required this.title,
    required this.message,
    required this.onTap,
    required this.icon,
  });
  final Tone tone;
  final IconData icon;
  final String title, message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(K.pad, 10, K.pad, 0),
    child: KCard(
      color: tone.bg,
      radius: K.rMd,
      padding: const EdgeInsets.fromLTRB(K.s4, K.s3, K.s3, K.s3),
      haptic: true,
      onTap: onTap,
      child: Row(
        children: [
          Icon(icon, color: tone.fg, size: 22),
          const SizedBox(width: K.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: K.bodyStrong.copyWith(color: tone.fg)),
                Text(message, style: K.small.copyWith(color: tone.fg)),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}
