part of 'home_screen.dart';

/// Small square outlined icon button, as beside "My accounts".
class _BoxIconButton extends StatelessWidget {
  const _BoxIconButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: tooltip,
    child: Semantics(
      button: true,
      label: tooltip,
      excludeSemantics: true,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.center,
          child: Container(
            width: 30,
            height: 30,
            decoration: BoxDecoration(
              border: Border.all(color: K.outline),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Icon(icon, size: 18, color: K.text),
          ),
        ),
      ),
    ),
  );
}
