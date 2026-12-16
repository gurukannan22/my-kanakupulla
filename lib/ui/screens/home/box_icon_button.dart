part of 'home_screen.dart';

/// Rounded square action button beside Home section headers.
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
    child: GlassPress(
      haptic: true,
      onTap: onTap,
      child: Semantics(
        label: tooltip,
        excludeSemantics: true,
        child: Container(
          width: 48,
          height: 48,
          alignment: Alignment.centerRight,
          child: Container(
            width: 34,
            height: 34,
            decoration: BoxDecoration(
              color: K.surface,
              border: Border.all(color: K.border),
              borderRadius: BorderRadius.circular(K.rSm),
            ),
            child: Icon(icon, size: 19, color: K.text),
          ),
        ),
      ),
    ),
  );
}
