part of 'debts_screen.dart';

class _DialPill extends StatelessWidget {
  const _DialPill({
    required this.label,
    required this.icon,
    required this.onTap,
  });
  final String label;
  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: K.surface,
      elevation: 6,
      shape: const StadiumBorder(),
      clipBehavior: Clip.antiAlias,
      child: PressInk(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 13),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 20, color: K.button),
              const SizedBox(width: 10),
              Text(label, style: K.title),
            ],
          ),
        ),
      ),
    );
  }
}

/// The add button. The open one sits over the page and turns into a cross.
class _AddDebtButton extends StatelessWidget {
  const _AddDebtButton({required this.open, required this.onPressed});
  final bool open;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final still = MediaQuery.disableAnimationsOf(context);
    return FloatingActionButton(
      heroTag: null,
      tooltip: open ? 'Close menu' : 'Add a debt',
      backgroundColor: K.button,
      foregroundColor: Colors.white,
      shape: const CircleBorder(),
      onPressed: onPressed,
      child: TweenAnimationBuilder<double>(
        tween: Tween(begin: 0, end: open ? .125 : 0),
        duration: still ? Duration.zero : const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        builder: (_, turns, child) =>
            Transform.rotate(angle: turns * 6.283185307179586, child: child),
        child: const Icon(Icons.add, size: 28),
      ),
    );
  }
}
