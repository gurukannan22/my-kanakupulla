part of 'record_editor.dart';

/// Label above a value, with a drop-down arrow when it can be changed.
class _LineValue extends StatelessWidget {
  const _LineValue({
    required this.label,
    required this.value,
    this.onTap,
    this.account,
    this.enabled = true,
  });
  final String label, value;
  final LedgerAccount? account;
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
      child: switch (account) {
        final selected? => AccountLabel(
              selected,
              label: value,
              maxLines: 2,
              style: _valueStyle,
            ),
        null => Text(value, style: _valueStyle),
      },
    ),
  );

  TextStyle get _valueStyle =>
      K.body.copyWith(fontSize: 18, color: enabled ? K.text : K.faint);
}
