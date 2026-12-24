part of 'account_detail_screen.dart';

class _AdjustOption extends StatelessWidget {
  const _AdjustOption({
    required this.title,
    required this.subtitle,
    required this.onTap,
  });
  final String title, subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => PressInk(
    onTap: onTap,
    borderRadius: BorderRadius.circular(K.rMd),
    child: Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: K.soft,
        borderRadius: BorderRadius.circular(K.rMd),
        border: Border.all(color: K.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: K.h3),
          const SizedBox(height: 4),
          Text(subtitle, style: K.body),
        ],
      ),
    ),
  );
}
