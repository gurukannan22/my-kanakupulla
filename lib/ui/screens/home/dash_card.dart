part of 'home_screen.dart';

/// A Home dashboard card: title, "See all", overflow menu, then content.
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
  Widget build(BuildContext context) {
    // Large text keeps the arrow only, so the title keeps its room.
    final compact = MediaQuery.textScalerOf(context).scale(1) > 1.3;
    return RepaintBoundary(
      child: Padding(
        padding: const EdgeInsets.only(bottom: K.s3),
        child: KCard(
          padding: EdgeInsets.zero,
          borderColor: K.border,
          radius: K.rMd,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: EdgeInsets.fromLTRB(
                  K.s4,
                  K.s1,
                  onHide == null ? K.s2 : 0,
                  padChild ? 0 : K.s1,
                ),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Row(
                    children: [
                      Expanded(
                        child: Semantics(
                          header: true,
                          child: Text(title, style: K.h3),
                        ),
                      ),
                      if (onMore != null && compact)
                        IconButton(
                          tooltip: 'See all, $title',
                          onPressed: onMore,
                          icon: Icon(
                            Icons.chevron_right_rounded,
                            color: K.button,
                          ),
                        )
                      else if (onMore != null)
                        TextButton(
                          onPressed: onMore,
                          style: TextButton.styleFrom(
                            foregroundColor: K.button,
                            padding: const EdgeInsets.symmetric(
                              horizontal: K.s2,
                            ),
                            visualDensity: VisualDensity.compact,
                            minimumSize: const Size(48, 40),
                          ),
                          child: Semantics(
                            label: 'See all, $title',
                            excludeSemantics: true,
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'See all',
                                  style: K.label.copyWith(
                                    color: K.button,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: K.button,
                                ),
                              ],
                            ),
                          ),
                        ),
                      if (onHide != null)
                        PopupMenuButton<void>(
                          tooltip: '$title options',
                          icon: Icon(
                            Icons.more_vert_rounded,
                            size: 20,
                            color: K.muted,
                          ),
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
              ),
              if (!padChild) Divider(height: 1, color: K.divider),
              Padding(
                padding: padChild
                    ? const EdgeInsets.fromLTRB(K.s4, K.s1, K.s4, K.s4)
                    : EdgeInsets.zero,
                child: child,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
