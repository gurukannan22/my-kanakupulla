part of 'record_editor.dart';

class _ActionLink extends StatelessWidget {
  const _ActionLink(this.label, this.onTap);
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: K.pad, vertical: 16),
      child: Text(
        label,
        style: K.bodyStrong.copyWith(color: K.transfer, fontSize: 17),
      ),
    ),
  );
}
