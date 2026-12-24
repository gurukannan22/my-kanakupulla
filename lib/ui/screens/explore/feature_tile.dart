import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/k_card.dart';
import '../../common/menu_group.dart';
import '../../common/menu_row.dart';
import '../../theme.dart';
import 'app_features.dart';

/// White icon on the feature's own colour, the same everywhere it appears.
class FeatureIcon extends StatelessWidget {
  const FeatureIcon(this.feature, {super.key, this.size = 40, this.icon});
  final AppFeature feature;

  /// For one part of a feature, such as a loan in Debts and loans.
  final IconData? icon;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: ShapeDecoration(
      color: menuTileFill(feature.color, contrast: 4.5),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(size * .3),
      ),
    ),
    child: Icon(icon ?? feature.icon, size: size * .54, color: Colors.white),
  );
}

/// Features as tiles, two across, each showing what is going on in it.
class FeatureGrid extends ConsumerWidget {
  const FeatureGrid(this.features, {super.key});
  final List<AppFeature> features;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final onDevice = ref.watch(deviceServicesProvider) != null;
    final today = DateUtils.dateOnly(DateTime.now());
    final shown = [
      for (final f in features)
        if (f.available(app, onDevice: onDevice)) f,
    ];
    return TileGrid([
      for (final f in shown)
        ColorTile(
          color: f.color,
          icon: f.icon,
          title: f.shortTitle,
          status: f.status(app, today),
          alert: f.needsYou(app, today),
          onTap: () => f.open(context, app),
        ),
    ]);
  }
}

/// [children] two across, or one where there is little room.
class TileGrid extends StatelessWidget {
  const TileGrid(this.children, {super.key});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, box) {
        final scale = MediaQuery.textScalerOf(context).scale(1);
        final columns = box.maxWidth < 300 || scale > 1.3 ? 1 : 2;
        return Column(
          children: [
            for (var i = 0; i < children.length; i += columns)
              Padding(
                padding: EdgeInsets.only(top: i == 0 ? 0 : K.s2),
                child: IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Expanded(child: children[i]),
                      if (columns == 2) ...[
                        const SizedBox(width: K.s2),
                        Expanded(
                          child: i + 1 < children.length
                              ? children[i + 1]
                              : const SizedBox.shrink(),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
          ],
        );
      },
    );
  }
}

/// A tile in one solid colour: an icon, a name and what is going on there.
class ColorTile extends StatelessWidget {
  const ColorTile({
    super.key,
    required this.color,
    required this.icon,
    required this.title,
    required this.status,
    this.alert = false,
    this.onTap,
  });
  final Color color;
  final IconData icon;
  final String title, status;
  final bool alert;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final fill = menuTileFill(color, contrast: 5);
    return Semantics(
      button: true,
      child: KCard(
        color: fill,
        padding: const EdgeInsets.fromLTRB(K.s4, K.s3, K.s3, K.s3),
        haptic: true,
        onTap: onTap,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: K.onTint, size: 26),
                const Spacer(),
                if (alert)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: K.onTint,
                      borderRadius: BorderRadius.circular(K.rPill),
                    ),
                    child: Text(
                      'Check',
                      style: K.label.copyWith(
                        color: fill,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: K.s4),
            // One long word shrinks a little instead of breaking.
            if (title.contains(' '))
              Text(title, style: K.title.copyWith(color: K.onTint))
            else
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(title, style: K.title.copyWith(color: K.onTint)),
              ),
            Text(
              status,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: K.small.copyWith(color: K.onTintMuted),
            ),
          ],
        ),
      ),
    );
  }
}

/// Features as rows under a heading, for the ones used less often.
class FeatureRows extends ConsumerWidget {
  const FeatureRows({super.key, required this.title, required this.features});
  final String title;
  final List<AppFeature> features;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final onDevice = ref.watch(deviceServicesProvider) != null;
    final today = DateUtils.dateOnly(DateTime.now());
    return MenuGroup(
      title: title,
      children: [
        for (final f in features)
          if (f.available(app, onDevice: onDevice))
            MenuRow(
              icon: f.icon,
              leading: FeatureIcon(f, size: 42),
              title: f.title,
              subtitle: f.status(app, today),
              onTap: () => f.open(context, app),
            ),
      ],
    );
  }
}
