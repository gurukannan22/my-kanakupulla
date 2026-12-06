part of 'record_editor.dart';

class _AddButton extends StatelessWidget {
  const _AddButton(this.label, {required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: onPressed,
    style: OutlinedButton.styleFrom(
      foregroundColor: K.text,
      side: BorderSide(color: K.border),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
    ),
    icon: CircleAvatar(
      radius: 11,
      backgroundColor: K.transfer,
      child: const Icon(Icons.add, size: 16, color: Colors.white),
    ),
    label: Text(label),
  );
}
