part of 'couple_mode_screen.dart';

class _Avatar extends StatelessWidget {
  const _Avatar(this.letter, this.tone);
  final String letter;
  final Tone tone;
  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: tone.bg,
      shape: BoxShape.circle,
      border: Border.all(color: K.surface, width: 2),
    ),
    child: Text(
      letter,
      style: TextStyle(fontWeight: FontWeight.w700, color: tone.fg),
    ),
  );
}
