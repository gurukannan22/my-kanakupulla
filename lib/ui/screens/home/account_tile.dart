part of 'home_screen.dart';

/// Solid colour account tile: badge, account name, and tabular balance. Without
/// [color] it draws the bordered "Add account" card.
class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.width,
    required this.height,
    required this.label,
    required this.onTap,
    this.icon,
    this.badge,
    this.typeMark,
    this.color,
    this.balance,
  });

  final double width;
  final double height;
  final String label;
  final IconData? icon;
  final Widget? badge;
  final IconData? typeMark;
  final Color? color;
  final String? balance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final add = color == null;
    return SizedBox(
      width: width,
      height: height,
      child: GlassPress(
        haptic: true,
        onTap: onTap,
        child: Material(
          color: color ?? K.surface,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: add ? BorderSide(color: K.border) : BorderSide.none,
          ),
          clipBehavior: Clip.antiAlias,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            child: add
                ? Row(
                    children: [
                      IconSquare(
                        Icons.add_rounded,
                        tone: K.blue,
                        size: 30,
                        radius: 8,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Add account',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: K.bodyStrong.copyWith(color: K.button),
                        ),
                      ),
                    ],
                  )
                : Column(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          if (badge case final leading?)
                            leading
                          else
                            DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: .22),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: SizedBox.square(
                                dimension: 22,
                                child: Icon(
                                  icon ?? Icons.account_balance_wallet_outlined,
                                  size: 13,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          const SizedBox(width: 7),
                          Expanded(
                            child: Text(
                              label,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                height: 1.2,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        children: [
                          Expanded(
                            child: FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                balance ?? '',
                                maxLines: 1,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 16,
                                  fontWeight: FontWeight.w700,
                                  height: 1.15,
                                  fontFeatures: [FontFeature.tabularFigures()],
                                ),
                              ),
                            ),
                          ),
                          if (typeMark != null)
                            Padding(
                              padding: const EdgeInsets.only(left: 6),
                              child: Icon(
                                typeMark,
                                size: 21,
                                color: Colors.white70,
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
