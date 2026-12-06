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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: KCard(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: EdgeInsets.fromLTRB(16, onHide == null ? 14 : 4, 4, 0),
            child: Row(
              children: [
                Expanded(
                  child: Text(title, style: K.h3.copyWith(fontSize: 17)),
                ),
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
          Padding(
            padding: padChild
                ? const EdgeInsets.fromLTRB(16, 6, 16, 14)
                : const EdgeInsets.only(top: 6),
            child: child,
          ),
          if (onMore != null) ...[
            const Divider(height: 1),
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: TextButton(
                  onPressed: onMore,
                  child: const Text('Show more'),
                ),
              ),
            ),
          ],
        ],
      ),
    ),
  );
}
