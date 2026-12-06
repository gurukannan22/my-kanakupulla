part of 'home_screen.dart';

/// Solid colour account tile: icon and name over the balance. Without
/// [color] it draws the outlined "Add account" tile.
class _AccountTile extends StatelessWidget {
  const _AccountTile({
    required this.width,
    required this.height,
    required this.label,
    required this.onTap,
    this.icon,
    this.bank,
    this.color,
    this.balance,
  });

  final double width;
  final double height;
  final String label;
  final IconData? icon;
  final String? bank;
  final Color? color;
  final String? balance;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final add = color == null;
    return SizedBox(
      width: width,
      height: height,
      child: Material(
        color: color ?? Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(add ? 6 : 4),
          side: add ? BorderSide(color: K.outline) : BorderSide.none,
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
            child: add
                ? Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Add\naccount',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: K.button,
                            fontSize: 11,
                            height: 1.15,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                      Icon(Icons.add_rounded, size: 20, color: K.button),
                    ],
                  )
                : Row(
                    children: [
                      if (bank case final name?) ...[
                        BankLogo(name, size: 22),
                        const SizedBox(width: 4),
                      ],
                      Expanded(
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.center,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                if (bank == null) ...[
                                  Icon(icon, size: 11, color: Colors.white),
                                  const SizedBox(width: 3),
                                ],
                                Expanded(
                                  child: Text(
                                    label,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 10,
                                      height: 1.2,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 2),
                            FittedBox(
                              fit: BoxFit.scaleDown,
                              alignment: Alignment.centerLeft,
                              child: Text(
                                balance ?? '',
                                maxLines: 1,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12,
                                  height: 1.2,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}
