part of 'home_screen.dart';

/// A Home dashboard card: title, overflow menu, content and "Show more".
class _DashCard extends StatelessWidget {
  const _DashCard({
    required this.title,
    required this.child,
    this.onHide,
    this.onMore,
    this.padChild = true,
  });
  final String title;
  final Widget child;
  final VoidCallback? onHide, onMore;
  final bool padChild;

  @override
  Widget build(BuildContext context) => RepaintBoundary(
    child: Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: KCard(
      padding: EdgeInsets.zero,
      borderColor: K.border,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              onHide == null ? 14 : 6,
              onHide == null ? 16 : 4,
              padChild ? 4 : 6,
            ),
            child: Row(
              children: [
                Expanded(child: Text(title, style: K.h3)),
                if (onHide != null)
                  PopupMenuButton<void>(
                    tooltip: '$title options',
                    icon: Icon(Icons.more_vert_rounded, color: K.muted),
                    itemBuilder: (_) => [
                      PopupMenuItem(
                        onTap: onHide,
                        child: const Text('Hide card'),
                      ),
                    ],
                  ),
              ],
            ),
          ),
          if (!padChild) Divider(height: 1, color: K.divider),
          Padding(
            padding: padChild
                ? const EdgeInsets.fromLTRB(16, 4, 16, 14)
                : EdgeInsets.zero,
            child: child,
          ),
          if (onMore != null) ...[
            Divider(height: 1, color: K.divider),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                child: TextButton.icon(
                  onPressed: onMore,
                  icon: const Icon(Icons.arrow_forward_rounded, size: 16),
                  iconAlignment: IconAlignment.end,
                  label: const Text('Show more'),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  ),
  );
}
