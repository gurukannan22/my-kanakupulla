part of 'reports_screen.dart';

/// One question with its answer: a title, the question in plain words, then
/// the figure and the chart.
class _StatCard extends StatelessWidget {
  const _StatCard(
    this.title,
    this.question,
    this.children, {
    this.strips = const [],
  });
  final String title;
  final String? question;
  final List<Widget> children;

  /// Account rows in their own colour, a little wider than the text above.
  final List<Widget> strips;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(K.pad, K.s5, K.pad, 0),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(header: true, child: Text(title, style: K.h3)),
              if (question != null) ...[
                const SizedBox(height: 2),
                Text(question!, style: K.small),
              ],
              const SizedBox(height: K.s3),
              ...children,
            ],
          ),
        ),
        for (final strip in strips)
          Padding(padding: const EdgeInsets.only(bottom: 6), child: strip),
      ],
    ),
  );
}

/// The tab's answer in one figure, with its chart, on the coloured top.
class _Hero extends ConsumerWidget {
  const _Hero(this.label, this.value, {this.note, this.chart});
  final String label, value;
  final String? note;
  final Widget? chart;

  @override
  Widget build(BuildContext context, WidgetRef ref) => HeaderBlock(
    // Hidden amounts have a block of their own above this one.
    first: ref.watch(
      bookStateProvider.select((book) => book.controller.showBalance),
    ),
    padding: const EdgeInsets.fromLTRB(K.s5, K.s3, K.s5, K.s4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeaderFigure(
          label: label,
          figure: Text(value, style: K.heroAmount),
          note: note,
        ),
        if (chart != null) ...[const SizedBox(height: K.s3), chart!],
      ],
    ),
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
  Widget build(BuildContext context) => Container(
    padding: EdgeInsets.symmetric(vertical: color == null ? K.s3 : 6),
    decoration: color == null
        ? BoxDecoration(
            border: Border(bottom: BorderSide(color: K.divider)),
          )
        : null,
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

/// A tappable or plain row of one section.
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
          if (leading != null) ...[leading!, const SizedBox(width: 14)],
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
  Widget build(BuildContext context, WidgetRef ref) => HeaderBlock(
    padding: const EdgeInsets.fromLTRB(K.s5, K.s3, K.s5, K.s2),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Charts are hidden along with your amounts.', style: K.headerNote),
        const SizedBox(height: K.s2),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: K.onTint,
            side: const BorderSide(color: K.onTintMuted),
          ),
          onPressed: ref.read(bookControllerProvider).toggleBalance,
          icon: const Icon(Icons.visibility_outlined, size: 18),
          label: const Text('Show amounts'),
        ),
      ],
    ),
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
      ExcludeSemantics(child: KProgress(part, fill: color)),
      if (note != null) ...[
        const SizedBox(height: K.s1),
        Text(note!, style: K.small),
      ],
    ],
  );
}

/// Name and signed amount above a bar that leaves the middle to the right for
/// more and to the left for less.
class _ChangeBar extends StatelessWidget {
  const _ChangeBar(
    this.stats,
    this.label,
    this.change, {
    required this.largest,
    this.goodWhenMore = true,
    this.color,
    this.note,
  });
  final _Stats stats;
  final String label;
  final int change;

  /// The largest change beside it, whichever way it went.
  final int largest;

  /// Off for spending, where more is the direction to watch.
  final bool goodWhenMore;

  /// For a change that is neither good nor bad.
  final Color? color;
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
          MoneyLabel(stats.signed(change), style: K.bodyStrong),
        ],
      ),
      const SizedBox(height: K.s1),
      if (stats.shown)
        StatDelta(
          largest == 0 ? 0 : change / largest,
          color ??
              ((change > 0) == goodWhenMore
                  ? ChartColors.moneyIn
                  : ChartColors.moneyOut),
        ),
      if (note != null) ...[
        const SizedBox(height: K.s1),
        Text(note!, style: K.small),
      ],
    ],
  );
}

String _nameOf(String name, {StatGroup by = StatGroup.category}) =>
    name.isEmpty ? by.none : name;

/// A share of a whole as a ring, with what it means beside it.
class _Share extends StatelessWidget {
  const _Share(this.percent, this.title, this.note, {this.high = false});
  final int percent;
  final String title;
  final String? note;

  /// More than is usually good.
  final bool high;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: K.s2),
    child: Row(
      children: [
        StatRing(
          percent: percent,
          color: high ? ChartColors.moneyOut : context.tintInk,
          label: title,
        ),
        const SizedBox(width: K.s4),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(title, style: K.title),
              if (note != null) ...[
                const SizedBox(height: 2),
                Text(note!, style: K.small),
              ],
            ],
          ),
        ),
      ],
    ),
  );
}

/// An account on its own colour, opening its page.
class _AccountStrip extends StatelessWidget {
  const _AccountStrip(this.stats, this.account, this.amount, {this.note});
  final _Stats stats;
  final LedgerAccount account;
  final int amount;
  final String? note;

  @override
  Widget build(BuildContext context) {
    final color = homeAccountTileColor(
      account,
      stats.accounts.indexOf(account),
    );
    return ColorStrip(
      color: color,
      leading: AccountBadge(
        account,
        size: 38,
        radius: 11,
        color: Color.lerp(color, Colors.white, .22),
      ),
      title: account.name,
      subtitle: note,
      amount: stats.amount(amount),
      onTap: () => _openAccount(context, stats, account),
    );
  }
}

/// A category's or label's colour, strong enough for white icons. Payees have
/// none of their own.
Color _groupColor(
  BuildContext context,
  String name, {
  StatGroup by = StatGroup.category,
}) => switch (by) {
  StatGroup.category => solidTone(categoryTone(name)),
  StatGroup.label => solidTone(labelTone(name)),
  StatGroup.payee || StatGroup.recipient => context.tintInk,
};

class _GroupCircle extends StatelessWidget {
  const _GroupCircle(this.name, {this.by = StatGroup.category});
  final String name;
  final StatGroup by;

  @override
  Widget build(BuildContext context) => by == StatGroup.category
      ? CategoryCircle(name)
      : CircleAvatar(
          radius: 21,
          backgroundColor: by == StatGroup.payee || by == StatGroup.recipient
              ? context.tint
              : _groupColor(context, name, by: by),
          child: Icon(
            switch (by) {
              StatGroup.payee => Icons.storefront_outlined,
              StatGroup.recipient when name.isEmpty =>
                Icons.help_outline_rounded,
              StatGroup.recipient when name == 'Me' =>
                Icons.person_outline_rounded,
              StatGroup.recipient when name == 'Household' =>
                Icons.home_outlined,
              StatGroup.recipient => Icons.group_outlined,
              _ => labelIcon(name),
            },
            size: 22,
            color: Colors.white,
          ),
        );
}
