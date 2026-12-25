part of 'home_screen.dart';

/// Tonal account tile: badge, account name, tabular balance, and optional
/// credit utilisation bar. Without [color] it draws the outlined "Add" tile.
class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.width,
    required this.height,
    required this.label,
    required this.onTap,
    this.badge,
    this.typeMark,
    this.typeTag,
    this.network,
    this.color,
    this.balance,
    this.utilisation,
    this.meterSpace = false,
    this.due,
    this.position = 0,
  });

  final double width;
  final double height;
  final String label;
  final Widget? badge;
  final IconData? typeMark;
  final String? typeTag;

  /// Card network drawn as its logo; [typeTag] then holds only the last four.
  final String? network;
  final Color? color;
  final String? balance;
  final double? utilisation;

  /// Leaves room for the bar when only other tiles show one, so every amount
  /// in a row sits on one line.
  final bool meterSpace;

  /// Card payment note such as "Due in 3d", shown as a pill beside the name.
  final String? due;

  /// Place in the grid, used to stagger the entrance.
  final int position;
  final VoidCallback onTap;

  static const _amber = Color(0xFFFFD580);

  @override
  Widget build(BuildContext context) {
    final add = color == null;
    final radius = BorderRadius.circular(K.rMd);
    final decoration = add
        ? BoxDecoration(
            borderRadius: radius,
            border: Border.all(color: K.outline),
          )
        : BoxDecoration(color: color, borderRadius: radius);
    final semantics = [
      label,
      ?balance,
      ?network,
      ?typeTag,
      ?due,
      if (utilisation case final u?) '${(u * 100).round()}% of limit used',
    ].join(', ');
    return _TileEntrance(
      position: position,
      child: SizedBox(
        width: width,
        height: height,
        child: Semantics(
          button: true,
          label: semantics,
          excludeSemantics: true,
          child: GlassPress(
            haptic: true,
            onTap: onTap,
            child: DecoratedBox(
              decoration: decoration,
              child: ClipRRect(
                borderRadius: radius,
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: K.s3,
                    vertical: 10,
                  ),
                  child: add ? _addContent() : _accountContent(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _addContent() => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      Icon(Icons.add_rounded, color: K.muted, size: 22),
      const SizedBox(width: K.s2),
      Flexible(
        child: Text(
          label,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: K.bodyStrong.copyWith(color: K.muted),
        ),
      ),
    ],
  );

  Widget _accountContent() {
    final urgent = due == 'Overdue' || due == 'Due today';
    return Column(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            if (badge case final leading?) ...[
              leading,
              const SizedBox(width: K.s2),
            ],
            Expanded(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontFamily: K.font,
                  color: Colors.white,
                  fontSize: 14.5,
                  fontWeight: FontWeight.w600,
                  height: 1.2,
                ),
              ),
            ),
            if (due case final note?)
              Flexible(
                flex: 2,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerEnd,
                    child: _TilePill(
                      note,
                      background: urgent
                          ? _amber
                          : Colors.white.withValues(alpha: .18),
                      foreground: urgent
                          ? const Color(0xFF3A2A00)
                          : Colors.white.withValues(alpha: .95),
                    ),
                  ),
                ),
              ),
          ],
        ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                Expanded(
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: SnappySwitcher(
                      slideOffset: const Offset(0, .25),
                      child: Text(
                        balance ?? '',
                        key: ValueKey(balance),
                        maxLines: 1,
                        style: TextStyle(
                          fontFamily: K.font,
                          color: Colors.white,
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          height: 1.15,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                  ),
                ),
                if (typeTag case final tag?)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: _TilePill(
                      tag,
                      background: Colors.white.withValues(alpha: .16),
                      foreground: Colors.white.withValues(alpha: .94),
                    ),
                  ),
                if (network case final net?)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: ExcludeSemantics(
                      child: PaymentNetworkLogo(net, height: 16),
                    ),
                  )
                else if (typeTag == null && typeMark != null)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Icon(
                      typeMark,
                      size: 18,
                      color: Colors.white.withValues(alpha: .72),
                    ),
                  ),
              ],
            ),
            if (utilisation case final ratio?) ...[
              const SizedBox(height: 6),
              _UsageMeter(ratio, high: ratio >= .85 ? _amber : null),
            ] else if (meterSpace)
              const SizedBox(height: 6 + _UsageMeter.height),
          ],
        ),
      ],
    );
  }
}

/// Small rounded label on a coloured tile (network tag or due note).
class _TilePill extends StatelessWidget {
  const _TilePill(
    this.text, {
    required this.background,
    required this.foreground,
  });

  final String text;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: background,
      borderRadius: BorderRadius.circular(K.rXs),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 4.5, vertical: 2.5),
      child: Text(
        text,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontFamily: K.font,
          color: foreground,
          fontSize: 11,
          fontWeight: FontWeight.w700,
          letterSpacing: .2,
          height: 1.1,
          fontFeatures: const [FontFeature.tabularFigures()],
        ),
      ),
    ),
  );
}

/// Credit used against the limit; springs in from empty on first show.
class _UsageMeter extends StatelessWidget {
  const _UsageMeter(this.ratio, {this.high});
  final double ratio;
  final Color? high;

  static const height = 4.0;

  @override
  Widget build(BuildContext context) => SizedBox(
    height: height,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: .2),
        borderRadius: BorderRadius.circular(K.rBar),
      ),
      child: SpringValue(
        value: ratio,
        builder: (context, v, _) => FractionallySizedBox(
          alignment: Alignment.centerLeft,
          // Keep a visible sliver for tiny balances.
          widthFactor: v.clamp(0.0, 1.0) == 0 ? 0 : v.clamp(.04, 1.0),
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: high ?? Colors.white.withValues(alpha: .9),
              borderRadius: BorderRadius.circular(K.rBar),
            ),
          ),
        ),
      ),
    ),
  );
}

/// Settles a tile into place on first show, a beat after the one before it.
/// It only scales: the card around it already fades in.
class _TileEntrance extends StatelessWidget {
  const _TileEntrance({required this.position, required this.child});
  final int position;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final delay = 24.0 * position.clamp(0, 5);
    final total = 180 + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total.round()),
      curve: Interval(delay / total, 1, curve: kEnterCurve),
      child: child,
      builder: (context, t, child) =>
          Transform.scale(scale: .94 + .06 * t, child: child),
    );
  }
}
