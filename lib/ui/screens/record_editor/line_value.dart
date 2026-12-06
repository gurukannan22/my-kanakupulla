part of 'record_editor.dart';

/// Label above a value, with a drop-down arrow when it can be changed.
class _LineValue extends StatelessWidget {
  const _LineValue({
    required this.label,
    required this.value,
    this.onTap,
    this.enabled = true,
  });
  final String label, value;
  final VoidCallback? onTap;
  final bool enabled;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    child: InputDecorator(
      decoration: _line(label).copyWith(
        enabled: enabled,
        suffixIcon: onTap == null
            ? null
            : Icon(Icons.arrow_drop_down, color: K.text),
      ),
      child: Text(
        value,
        style: K.body.copyWith(fontSize: 18, color: enabled ? K.text : K.faint),
      ),
    ),
  );
}
