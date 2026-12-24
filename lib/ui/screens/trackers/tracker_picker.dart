import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../explore/app_features.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../../domain/tracked_services.dart';
import '../../common/book_scope.dart';
import '../../common/menu_row.dart';
import '../../common/pill_choices.dart';
import '../../common/press_scale.dart';
import '../../common/push_page.dart';
import '../../common/sub_page.dart';
import '../../common/thumb_bar.dart';
import '../../theme.dart';
import 'tracker_form.dart';
import 'tracker_presentation.dart';
import '../../common/page_tint.dart';
import '../../common/section_title.dart';

/// Picks what to track, with common services one tap away.
class TrackerPicker extends ConsumerStatefulWidget implements TintedPage {
  const TrackerPicker({super.key, this.kind});

  /// Opens on one kind of service; all of them when null.
  final TrackerKind? kind;

  @override
  Color pageTint(BuildContext context) => AppFeature.trackers.color;

  @override
  ConsumerState<TrackerPicker> createState() => _TrackerPickerState();
}

class _TrackerPickerState extends ConsumerState<TrackerPicker> {
  static const _all = 'All';
  final _search = TextEditingController();
  String _query = '';
  late TrackerKind? _kind = widget.kind;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _open(TrackedService service) async {
    final saved = await pushPage<PlannerItem>(
      context,
      TrackerForm(service: service),
    );
    if (saved != null && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final tracked = {
      for (final i in app.items)
        if (i.isTracked && !i.done) ?i.brand?.key,
    };
    final query = _query.trim();
    // A search looks everywhere, whichever kind is open.
    final kind = query.isEmpty ? _kind : null;
    final shown = trackedServices.where((s) => s.matches(query)).toList();
    return SubPage(
      title: 'What do you want to track?',
      bottom: ThumbSearch(
        controller: _search,
        hint: 'Netflix, medicine, bike insurance…',
        onChanged: (v) => setState(() => _query = v),
      ),
      children: [
        if (query.isEmpty)
          PillChoices(
            options: [_all, for (final k in TrackerKind.values) k.short],
            selected: _kind?.short ?? _all,
            onSelected: (v) => setState(
              () => _kind = TrackerKind.values
                  .where((k) => k.short == v)
                  .firstOrNull,
            ),
          ),
        for (final k in TrackerKind.values)
          if (kind == null || kind == k)
            if (shown.where((s) => trackerKindOf(s.preset) == k).toList()
                case final group when group.isNotEmpty) ...[
              const SizedBox(height: K.s3),
              SectionTitle(k.label),
              for (final s in group)
                MenuRow(
                  icon: Icons.add_rounded,
                  leading: ServiceLogo(preset: s.preset, service: s, size: 42),
                  title: s.name,
                  subtitle: tracked.contains(s.key) ? 'Already tracked' : null,
                  trailing: Icon(
                    Icons.add_circle_outline_rounded,
                    color: context.tintInk,
                  ),
                  onTap: () => _open(s),
                ),
            ],
        const SizedBox(height: K.s3),
        MenuRow(
          icon: Icons.add_rounded,
          title: query.isEmpty ? 'Add your own' : 'Add “$query”',
          subtitle: query.isEmpty
              ? 'Anything that is not in the list'
              : 'Choose its type next',
          onTap: () => _open(
            TrackedService(
              query,
              (_kind ?? TrackerKind.subscription).usualPreset,
            ),
          ),
        ),
      ],
    );
  }
}

/// Popular services as logo tiles. One already tracked carries a tick.
class ServiceGrid extends StatelessWidget {
  const ServiceGrid(
    this.services, {
    super.key,
    required this.onPicked,
    this.tracked = const {},
  });
  final List<TrackedService> services;
  final Set<String> tracked;
  final ValueChanged<TrackedService> onPicked;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final scale = MediaQuery.textScalerOf(context).scale(12) / 12;
      final columns = (box.maxWidth / (70 * scale)).floor().clamp(2, 8);
      final width = box.maxWidth / columns;
      return Wrap(
        runSpacing: K.s2,
        children: [
          for (final s in services)
            SizedBox(
              width: width,
              child: _ServiceTile(
                s,
                tracked: tracked.contains(s.key),
                onTap: () => onPicked(s),
              ),
            ),
        ],
      );
    },
  );
}

class _ServiceTile extends StatelessWidget {
  const _ServiceTile(
    this.service, {
    required this.tracked,
    required this.onTap,
  });
  final TrackedService service;
  final bool tracked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: tracked ? '${service.name}, already tracked' : service.name,
    excludeSemantics: true,
    onTap: onTap,
    child: PressInk(
      borderRadius: BorderRadius.circular(K.rSm),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: K.s2, horizontal: 3),
        child: Column(
          children: [
            Stack(
              clipBehavior: Clip.none,
              children: [
                ServiceLogo(preset: service.preset, service: service, size: 52),
                if (tracked)
                  Positioned(
                    right: -5,
                    bottom: -5,
                    child: Container(
                      decoration: BoxDecoration(
                        color: K.positive,
                        shape: BoxShape.circle,
                        border: Border.all(color: K.canvas, width: 2),
                      ),
                      child: const Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              service.name,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              textAlign: TextAlign.center,
              style: K.small.copyWith(color: K.text, height: 1.2),
            ),
          ],
        ),
      ),
    ),
  );
}
