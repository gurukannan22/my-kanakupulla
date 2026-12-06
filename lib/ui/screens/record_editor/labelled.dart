part of 'record_editor.dart';

class _Labelled extends StatelessWidget {
  const _Labelled({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.only(top: 4, bottom: 10),
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: K.divider)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(label, style: K.small.copyWith(color: K.muted, fontSize: 15)),
        const SizedBox(height: 8),
        child,
      ],
    ),
  );
}
