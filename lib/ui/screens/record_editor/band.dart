part of 'record_editor.dart';

/// A grey full-width section heading.
class _Band extends StatelessWidget {
  const _Band(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Container(
    color: K.canvas,
    padding: const EdgeInsets.symmetric(horizontal: K.pad, vertical: 18),
    child: Text(text, style: K.body.copyWith(color: K.muted)),
  );
}
