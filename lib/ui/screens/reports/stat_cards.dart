part of 'reports_screen.dart';

/// One question with its answer: a title, the question in plain words, then
/// the figure and the chart.
class _StatCard extends StatelessWidget {
  const _StatCard(this.title, this.question, this.children);
  final String title, question;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: K.s4),
    child: KCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Semantics(header: true, child: Text(title, style: K.title)),
          const SizedBox(height: 2),
          Text(question, style: K.small),
          const SizedBox(height: K.s4),
          ...children,
        ],
      ),
    ),
  );
}

class _Headline extends StatelessWidget {
  const _Headline(this.label, this.value, {this.note});
  final String label, value;
  final String? note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(label, style: K.label),
      const SizedBox(height: K.s1),
      FittedBox(
        fit: BoxFit.scaleDown,
        child: MoneyLabel(value, style: K.h1),
      ),
      if (note != null) ...[
        const SizedBox(height: K.s1),
        Text(note!, style: K.small),
      ],
      const SizedBox(height: K.s4),
    ],
  );
}

/// A name and a figure on one line, with an optional colour from the chart.
class _Line extends StatelessWidget {
  const _Line(
    this.label,
    this.value, {
    this.color,
    this.note,
    this.strong = false,
  });
  final String label, value;
  final Color? color;
  final String? note;
  final bool strong;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 6),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        AdaptivePair(
          primary: color == null
              ? Text(label, style: strong ? K.bodyStrong : K.body)
              : ChartKey(label, color!),
          secondary: Align(
            alignment: AlignmentDirectional.centerEnd,
            child: MoneyLabel(value, style: K.bodyStrong),
          ),
        ),
        if (note != null) Text(note!, style: K.small),
      ],
    ),
  );
}

/// A tappable or plain row inside a card, edge to edge.
class _Row extends StatelessWidget {
  const _Row({required this.child, this.onTap, this.leading});
  final Widget child;
  final Widget? leading;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => PressInk(
    borderRadius: BorderRadius.circular(K.rSm),
    onTap: onTap,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: K.s3),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (leading != null) ...[leading!, const SizedBox(width: K.s3)],
          Expanded(child: child),
        ],
      ),
    ),
  );
}

/// Shows the first few rows until asked for the rest.
class _Rows extends StatefulWidget {
  const _Rows(this.rows, this.noun, {super.key});
  final List<Widget> rows;
  final String noun;
  static const shown = 6;

  @override
  State<_Rows> createState() => _RowsState();
}

class _RowsState extends State<_Rows> {
  bool _all = false;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      ...(_all ? widget.rows : widget.rows.take(_Rows.shown)),
      if (widget.rows.length > _Rows.shown)
        TextButton(
          onPressed: () => setState(() => _all = !_all),
          child: Text(
            _all
                ? 'Show fewer'
                : 'Show all ${widget.rows.length} ${widget.noun}',
          ),
        ),
    ],
  );
}

/// Takes the place of the charts while amounts are hidden.
class _HiddenAmounts extends ConsumerWidget {
  const _HiddenAmounts();

  @override
  Widget build(BuildContext context, WidgetRef ref) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text('Charts are hidden along with your amounts.', style: K.body),
      const SizedBox(height: K.s2),
      OutlinedButton.icon(
        onPressed: ref.read(bookControllerProvider).toggleBalance,
        icon: const Icon(Icons.visibility_outlined, size: 18),
        label: const Text('Show amounts'),
      ),
    ],
  );
}

/// Name and amount above a bar showing its part of the largest value.
class _AmountBar extends StatelessWidget {
  const _AmountBar({
    required this.label,
    required this.amount,
    required this.part,
    required this.color,
    this.note,
  });
  final String label, amount;
  final double part;
  final Color color;
  final String? note;

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        spacing: K.s3,
        children: [
          Text(label, style: K.bodyStrong),
          MoneyLabel(amount, style: K.bodyStrong),
        ],
      ),
      const SizedBox(height: 6),
      SpringValue(
        value: part.clamp(0.0, 1.0),
        builder: (_, value, _) => Align(
          alignment: Alignment.centerLeft,
          child: FractionallySizedBox(
            widthFactor: part <= 0 ? 0 : value.clamp(.01, 1.0),
            child: Container(
              height: 8,
              decoration: BoxDecoration(
                color: color,
                borderRadius: BorderRadius.horizontal(
                  right: Radius.circular(K.rBar),
                ),
              ),
            ),
          ),
        ),
      ),
      if (note != null) ...[
        const SizedBox(height: K.s1),
        Text(note!, style: K.small),
      ],
    ],
  );
}

String _nameOf(String category, {bool byLabel = false}) =>
    category.isNotEmpty ? category : (byLabel ? 'No label' : 'Other');
