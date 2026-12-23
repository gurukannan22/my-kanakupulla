import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../../domain/tracked_services.dart';
import '../../common/book_scope.dart';
import '../../common/empty_state.dart';
import '../../common/icon_square.dart';
import '../../common/k_card.dart';
import '../../common/money_label.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../planner/plan_presentation.dart';
import 'tracker_detail_screen.dart';
import 'tracker_form.dart';
import 'tracker_presentation.dart';
import '../../common/press_scale.dart';

/// Everything that runs out, renews or charges by itself.
class TrackersScreen extends ConsumerWidget {
  const TrackersScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final app = ref.watch(bookStateProvider).controller;
    final today = DateUtils.dateOnly(DateTime.now());
    final items = app.items.where((i) => i.isTracked).toList()
      ..sort((a, b) => (a.date ?? today).compareTo(b.date ?? today));
    final totals = trackerTotals(items);
    bool needsMe(PlannerItem i) => switch (i.trackerStatus(today)) {
      TrackerStatus.overdue ||
      TrackerStatus.soon ||
      TrackerStatus.dateNeeded => true,
      _ => false,
    };
    final attention = items.where(needsMe).toList();
    final active = items
        .where((i) => i.trackerStatus(today) == TrackerStatus.active)
        .toList();
    final stopped = items
        .where((i) => i.trackerStatus(today) == TrackerStatus.stopped)
        .toList();
    final found = findRegularPayments(
      app.transactions,
      tracked: app.items,
      today: today,
    ).take(5).toList();
    void add() => pushPage(context, const TrackerPicker());

    return SubPage(
      title: 'Subscriptions and refills',
      actions: [
        IconButton(
          tooltip: 'Track something',
          onPressed: add,
          icon: const Icon(Icons.add_rounded),
        ),
      ],
      children: [
        if (items.isEmpty)
          EmptyState(
            icon: Icons.event_repeat_rounded,
            title: 'Nothing tracked yet',
            message:
                'Add subscriptions, recharges, medicines and renewals. '
                'You will see what is due and what they cost in a year.',
            actionLabel: 'Track something',
            onAction: add,
          )
        else if (totals.yearly > 0)
          KCard(
            color: K.sageBg,
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('About each month', style: K.small),
                      const SizedBox(height: 2),
                      MoneyLabel(
                        planAmount(_rupees(totals.monthly)),
                        style: K.h1,
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text('In a year', style: K.small),
                    const SizedBox(height: 2),
                    MoneyLabel(
                      planAmount(_rupees(totals.yearly)),
                      style: K.title,
                    ),
                  ],
                ),
              ],
            ),
          ),
        if (attention.isNotEmpty) _section('Needs attention', attention, today),
        for (final kind in TrackerKind.values)
          if (active.where((i) => i.trackerKind == kind).toList()
              case final group when group.isNotEmpty)
            _section(kind.label, group, today),
        if (found.isNotEmpty) ...[
          const SizedBox(height: K.s6),
          const SectionTitle(
            'Found in your records',
            subtitle: 'Paid regularly, but not tracked.',
          ),
          const SizedBox(height: K.s2),
          KCard(
            padding: const EdgeInsets.symmetric(vertical: K.s1),
            child: Column(
              children: [
                for (final f in found)
                  ListTile(
                    title: Text(
                      f.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: MoneyLabel(
                      '${planAmount(f.amount)}, paid ${f.times} times',
                      style: K.small,
                    ),
                    trailing: TextButton(
                      onPressed: () => pushPage(context, TrackerForm(found: f)),
                      child: const Text('Track'),
                    ),
                  ),
              ],
            ),
          ),
        ],
        if (stopped.isNotEmpty) _section('Stopped', stopped, today),
      ],
    );
  }

  Widget _section(String title, List<PlannerItem> items, DateTime today) =>
      Padding(
        padding: const EdgeInsets.only(top: K.s6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SectionTitle(title),
            const SizedBox(height: K.s2),
            KCard(
              padding: EdgeInsets.zero,
              child: Column(
                children: [
                  for (final (i, item) in items.indexed) ...[
                    if (i > 0) Divider(height: 1, indent: 64, color: K.divider),
                    _TrackerRow(item, today),
                  ],
                ],
              ),
            ),
          ],
        ),
      );
}

int _rupees(int paise) => (paise / 100).round() * 100;

class _TrackerRow extends StatelessWidget {
  const _TrackerRow(this.item, this.today);
  final PlannerItem item;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final status = item.trackerStatus(today);
    return PressInk(
      onTap: () => pushPage(context, TrackerDetailScreen(item.id)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: K.s4, vertical: K.s3),
        child: Row(
          children: [
            IconSquare(
              trackerIcon(item.payment.preset),
              tone: trackerTone(item.trackerKind!),
            ),
            const SizedBox(width: K.s3),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: K.title,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    trackerHeadline(item, today),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: K.small.copyWith(color: trackerStatusColor(status)),
                  ),
                ],
              ),
            ),
            if (item.amount > 0) ...[
              const SizedBox(width: K.s3),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  MoneyLabel(planAmount(item.amount), style: K.bodyStrong),
                  if (cadenceLabel(item) case final label?)
                    Text(label, style: K.small),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Picks what to track, with common services one tap away.
class TrackerPicker extends StatefulWidget {
  const TrackerPicker({super.key});

  @override
  State<TrackerPicker> createState() => _TrackerPickerState();
}

class _TrackerPickerState extends State<TrackerPicker> {
  String _query = '';

  Future<void> _open(TrackedService service) async {
    final saved = await pushPage<PlannerItem>(
      context,
      TrackerForm(service: service),
    );
    if (saved != null && mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final query = _query.trim();
    final shown = trackedServices.where((s) => s.matches(query)).toList();
    return SubPage(
      title: 'What do you want to track?',
      children: [
        TextField(
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.search,
          onChanged: (v) => setState(() => _query = v),
          decoration: const InputDecoration(
            hintText: 'Netflix, medicine, bike insurance…',
            prefixIcon: Icon(Icons.search_rounded),
          ),
        ),
        const SizedBox(height: K.s3),
        if (query.isNotEmpty)
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: const IconSquare(Icons.add_rounded),
            title: Text('Add “$query”'),
            subtitle: const Text('Choose its type next'),
            onTap: () =>
                _open(TrackedService(query, PaymentPreset.subscription)),
          ),
        for (final kind in TrackerKind.values)
          if (shown.where((s) => trackerKindOf(s.preset) == kind).toList()
              case final group when group.isNotEmpty) ...[
            const SizedBox(height: K.s4),
            Text(kind.label, style: K.label),
            const SizedBox(height: K.s2),
            Wrap(
              spacing: K.s2,
              runSpacing: K.s1,
              children: [
                for (final s in group)
                  ActionChip(
                    avatar: Icon(
                      trackerIcon(s.preset),
                      size: 18,
                      color: trackerTone(kind).fg,
                    ),
                    label: Text(s.name),
                    onPressed: () => _open(s),
                  ),
              ],
            ),
          ],
      ],
    );
  }
}
