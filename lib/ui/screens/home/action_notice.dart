part of 'home_screen.dart';

/// Tinted, tappable notice for something on Home that needs the owner's
/// attention, so it stands apart from the passive dashboard cards.
class _ActionNotice extends StatelessWidget {
  const _ActionNotice({
    required this.tone,
    required this.title,
    required this.message,
    required this.onTap,
    this.icon,
    this.leading,
  }) : assert(icon != null || leading != null);
  final Tone tone;
  final IconData? icon;
  final Widget? leading;
  final String title, message;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: K.s3),
    child: KCard(
      color: tone.bg,
      borderColor: tone.fg.withValues(alpha: .18),
      radius: K.rMd,
      padding: const EdgeInsets.fromLTRB(K.s3, K.s3, K.s2, K.s3),
      haptic: true,
      onTap: onTap,
      child: Row(
        children: [
          leading ??
              IconSquare(icon!, tone: Tone(K.surface, tone.fg), size: 40),
          const SizedBox(width: K.s3),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: K.title),
                const SizedBox(height: 2),
                Text(
                  message,
                  style: K.small.copyWith(color: K.text.withValues(alpha: .72)),
                ),
              ],
            ),
          ),
          const SizedBox(width: K.s1),
          Icon(Icons.chevron_right_rounded, color: tone.fg),
        ],
      ),
    ),
  );
}
