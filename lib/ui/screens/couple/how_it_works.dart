part of 'couple_mode_screen.dart';

class _HowItWorks extends StatelessWidget {
  const _HowItWorks();
  @override
  Widget build(BuildContext context) => MenuGroup(
    title: 'How it works',
    children: [
      MenuRow(
        icon: Icons.pin_outlined,
        title: '1. One of you generates a code',
        subtitle: 'Six characters, valid for 10 minutes, single use',
      ),
      MenuRow(
        icon: Icons.keyboard_outlined,
        tone: K.blue,
        title: '2. The other enters it',
        subtitle: 'Then you both see a Together space',
      ),
      MenuRow(
        icon: Icons.logout_rounded,
        tone: K.peach,
        title: '3. Leave any time',
        subtitle: 'Either of you can opt out, no approval needed',
      ),
    ],
  );
}
