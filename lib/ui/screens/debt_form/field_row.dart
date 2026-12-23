part of 'debt_form_page.dart';

class _FieldRow extends StatelessWidget {
  const _FieldRow({required this.label, required this.child, this.onTap});
  final String label;
  final Widget child;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Padding(
      padding: const EdgeInsets.only(top: 18, bottom: 10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: K.label),
          const SizedBox(height: 6),
          SizedBox(width: double.infinity, child: child),
        ],
      ),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (onTap == null)
          content
        else
          Semantics(
            button: true,
            child: PressInk(onTap: onTap, child: content),
          ),
        Divider(height: 1, color: K.divider),
      ],
    );
  }
}
