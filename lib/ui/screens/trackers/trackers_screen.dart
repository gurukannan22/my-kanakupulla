import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../explore/app_features.dart';
import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../../domain/tracked_services.dart';
import '../../common/add_action.dart';
import '../../common/animated_money.dart';
import '../../common/book_scope.dart';
import '../../common/money_label.dart';
import '../../common/press_scale.dart';
import '../../common/push_page.dart';
import '../../common/section_title.dart';
import '../../common/sub_page.dart';
import '../../theme.dart';
import '../planner/plan_presentation.dart';
import 'stock_meter.dart';
import 'tracker_actions.dart';
import 'tracker_detail_screen.dart';
import 'tracker_form.dart';
import 'tracker_picker.dart';
import 'tracker_presentation.dart';
import '../../common/segment_gap.dart';
import '../../common/header_block.dart';
import '../../common/row_actions.dart';
import '../../common/page_tint.dart';

/// Everything that runs out, renews or charges by itself.
class TrackersScreen extends ConsumerStatefulWidget implements TintedPage {
  const TrackersScreen({super.key});

  @override
  Color pageTint(BuildContext context) => AppFeature.trackers.color;

  @override
  ConsumerState<TrackersScreen> createState() => _TrackersScreenState();
}

class _TrackersScreenState extends ConsumerState<TrackersScreen> {
  /// Shows one kind only; everything when null.
  TrackerKind? _kind;

  @override
  Widget build(BuildContext context) {
    final app = ref.watch(bookStateProvider).controller;
    final show = app.showBalance;
    final today = DateUtils.dateOnly(DateTime.now());
    final all = app.items.where((i) => i.isTracked).toList()
      ..sort((a, b) => (a.date ?? today).compareTo(b.date ?? today));
    // Deleting the last one of a kind shows everything again.
    final kind = all.any((i) => i.trackerKind == _kind) ? _kind : null;
    final items = kind == null
        ? all
        : all.where((i) => i.trackerKind == kind).toList();
    List<PlannerItem> having(Set<TrackerStatus> statuses) =>
        items.where((i) => statuses.contains(i.trackerStatus(today))).toList();
    final attention = having({
      TrackerStatus.overdue,
      TrackerStatus.soon,
      TrackerStatus.dateNeeded,
    });
    final active = having({TrackerStatus.active});
    final stopped = having({TrackerStatus.stopped});
    final coming = comingPayments(items, today: today);
    final found = findRegularPayments(
      app.transactions,
      tracked: app.items,
      today: today,
    ).take(5).toList();
    void add([TrackerKind? kind]) =>
        pushPage(context, TrackerPicker(kind: kind));

    return SubPage(
      title: 'Subscriptions and refills',
      add: AddAction(
        label: 'Track',
        tooltip: 'Track something',
        onPressed: add,
      ),
      hero: all.isEmpty
          ? null
          : _Totals(
              trackerTotals(items),
              coming: coming,
              today: today,
              show: show,
            ),
      children: [
        if (all.isEmpty) ...[const _FirstOnes(), const SizedBox(height: K.s4)],
        _KindTiles(
          items: all,
          show: show,
          selected: kind,
          onSelected: (k) => setState(() => _kind = k == kind ? null : k),
          onAdd: add,
        ),
        const SizedBox(height: K.s3),
        const SegmentGap(),
        if (attention.isNotEmpty)
          _section(
            'Needs attention',
            attention,
            (i) => _AttentionRow(i, today, show: show),
          ),
        for (final k in TrackerKind.values)
          if (active.where((i) => i.trackerKind == k).toList() case final group
              when group.isNotEmpty)
            _section(k.label, group, (i) => _TrackerRow(i, today, show: show)),
        if (found.isNotEmpty && kind == null) ...[
          const SizedBox(height: K.s4),
          const SectionTitle(
            'Found in your records',
            subtitle: 'Paid regularly, but not tracked.',
          ),
          for (final f in found) _FoundRow(f, show: show),
        ],
        if (stopped.isNotEmpty)
          _section(
            'Stopped',
            stopped,
            (i) => _AttentionRow(i, today, show: show),
          ),
      ],
    );
  }

  Widget _section(
    String title,
    List<PlannerItem> items,
    Widget Function(PlannerItem) row,
  ) => Padding(
    padding: const EdgeInsets.only(top: K.s4),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionTitle(title, note: '${items.length}'),
        for (final item in items)
          KeyedSubtree(key: ValueKey(item.id), child: row(item)),
      ],
    ),
  );
}

/// A start for an empty screen: popular services, one tap from the form.
class _FirstOnes extends StatelessWidget {
  const _FirstOnes();

  static final _popular = [
    for (final key in const [
      'netflix',
      'jiohotstar',
      'amazon-prime',
      'spotify',
      'jio-recharge',
      'airtel-recharge',
      'medicine',
      'gas-cylinder',
    ])
      serviceByKey(key)!,
  ];

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      const SectionTitle(
        'Which of these do you use?',
        subtitle: 'See what is due, what is running out and what it all costs.',
      ),
      const SizedBox(height: K.s3),
      ServiceGrid(
        _popular,
        onPicked: (s) => pushPage(context, TrackerForm(service: s)),
      ),
    ],
  );
}

/// What everything costs, and the days it is paid on.
class _Totals extends StatelessWidget {
  const _Totals(
    this.totals, {
    required this.coming,
    required this.today,
    required this.show,
  });
  final TrackerTotals totals;
  final List<ComingPayment> coming;
  final DateTime today;
  final bool show;

  @override
  Widget build(BuildContext context) {
    final soon = coming.fold(0, (sum, c) => sum + c.item.amount);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        HeaderFigure(
          label: 'About each month',
          figure: show
              ? AnimatedMoney(
                  wholeRupees(totals.monthly),
                  format: planAmount,
                  style: K.heroAmount,
                )
              : Text(K.masked, style: K.heroAmount),
          trailing: Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text('In a year', style: K.headerNote),
              MoneyLabel(
                trackerAmount(wholeRupees(totals.yearly), show: show),
                style: K.h3.copyWith(color: K.onTint),
              ),
            ],
          ),
        ),
        if (coming.isNotEmpty) ...[
          const SizedBox(height: K.s4),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Next 30 days',
                  style: K.title.copyWith(color: K.onTint),
                ),
              ),
              MoneyLabel(
                trackerAmount(soon, show: show),
                style: K.title.copyWith(color: K.onTint),
              ),
            ],
          ),
          const SizedBox(height: K.s2),
          _Days(coming, today: today, show: show),
        ],
      ],
    );
  }
}

/// The coming weeks, a logo on every day something is paid. It ends with the
/// week of the last payment.
class _Days extends StatelessWidget {
  const _Days(this.coming, {required this.today, required this.show});
  final List<ComingPayment> coming;
  final DateTime today;
  final bool show;

  int _daysAway(ComingPayment c) =>
      paymentDay(c.date)
          .difference(paymentDay(today))
          .inDays
          .clamp(0, 34)
          .toInt();

  @override
  Widget build(BuildContext context) {
    final last = coming.map(_daysAway).reduce((a, b) => a > b ? a : b);
    final byDay = <int, List<ComingPayment>>{};
    for (final c in coming) {
      (byDay[_daysAway(c)] ??= []).add(c);
    }
    return Column(
      children: [
        for (var week = 0; week <= last ~/ 7; week++)
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              for (var i = week * 7; i < week * 7 + 7; i++)
                Expanded(child: _day(context, i, byDay[i] ?? const [])),
            ],
          ),
      ],
    );
  }

  Widget _day(BuildContext context, int i, List<ComingPayment> due) {
    final date = DateTime(today.year, today.month, today.day + i);
    final cell = Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Column(
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              '${date.day}',
              style: K.label.copyWith(
                color: K.onTint,
                fontWeight: due.isEmpty ? FontWeight.w500 : FontWeight.w700,
              ),
            ),
          ),
          const SizedBox(height: 3),
          SizedBox(
            height: 32,
            child: Center(
              child: due.isEmpty
                  ? const CircleAvatar(radius: 2, backgroundColor: K.onTintFill)
                  : Badge(
                      isLabelVisible: due.length > 1,
                      backgroundColor: K.onTint,
                      textColor: context.tint,
                      label: Text('${due.length}'),
                      child: ServiceLogo.forPlan(due.first.item, size: 30),
                    ),
            ),
          ),
        ],
      ),
    );
    if (due.isEmpty) return ExcludeSemantics(child: cell);
    return Semantics(
      button: true,
      label: [
        comingDayLabel(date, today),
        for (final c in due)
          '${c.item.title} ${trackerAmount(c.item.amount, show: show)}',
      ].join(', '),
      excludeSemantics: true,
      child: PressInk(
        borderRadius: BorderRadius.circular(K.s3),
        onTap: () => pushPage(context, TrackerDetailScreen(due.first.item.id)),
        child: cell,
      ),
    );
  }
}

/// One tile for each kind. It filters the page, or adds the first of a kind,
/// so every kind is visible from the start.
class _KindTiles extends StatelessWidget {
  const _KindTiles({
    required this.items,
    required this.show,
    required this.selected,
    required this.onSelected,
    required this.onAdd,
  });
  final List<PlannerItem> items;
  final bool show;
  final TrackerKind? selected;
  final ValueChanged<TrackerKind> onSelected, onAdd;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final large = MediaQuery.textScalerOf(context).scale(1) > 1.3;
      final width = box.maxWidth / (large ? 2 : 4);
      return Wrap(
        children: [
          for (final kind in TrackerKind.values)
            SizedBox(width: width, child: _tile(context, kind)),
        ],
      );
    },
  );

  Widget _tile(BuildContext context, TrackerKind kind) {
    final mine = items.where((i) => i.trackerKind == kind).toList();
    final totals = trackerTotals(mine);
    final chosen = kind == selected;
    final detail = mine.isEmpty
        ? 'Add the first'
        : totals.monthly > 0
        ? '${mine.length} · '
              '${trackerAmount(wholeRupees(totals.monthly), show: show)}/mo'
        : '${mine.length} · No cost';
    return Semantics(
      button: true,
      selected: chosen,
      child: PressInk(
        borderRadius: BorderRadius.circular(K.rSm),
        onTap: () {
          HapticFeedback.selectionClick();
          mine.isEmpty ? onAdd(kind) : onSelected(kind);
        },
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 3, vertical: K.s2),
          decoration: BoxDecoration(
            color: chosen ? K.soft : null,
            borderRadius: BorderRadius.circular(K.rSm),
          ),
          child: Column(
            children: [
              Icon(_icon(kind), size: 25, color: context.tintInk),
              const SizedBox(height: K.s1),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  kind.short,
                  style: K.label.copyWith(
                    color: K.text,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(detail, style: K.label),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static IconData _icon(TrackerKind kind) => switch (kind) {
    TrackerKind.subscription => Icons.play_circle_rounded,
    TrackerKind.recharge => Icons.smartphone_rounded,
    TrackerKind.refill => Icons.medication_rounded,
    TrackerKind.renewal => Icons.verified_user_rounded,
  };
}

class _TrackerRow extends StatelessWidget {
  const _TrackerRow(this.item, this.today, {required this.show, this.action});
  final PlannerItem item;
  final DateTime today;
  final bool show;

  /// A button under the row, for something that needs doing now.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final status = item.trackerStatus(today), stock = item.payment.stock;
    return PressInk(
      borderRadius: BorderRadius.circular(K.rSm),
      onTap: () {
        HapticFeedback.selectionClick();
        pushPage(context, TrackerDetailScreen(item.id));
      },
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: K.rowPad,
          vertical: K.s3,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Opacity(
              opacity: status == TrackerStatus.stopped ? .5 : 1,
              child: ServiceLogo.forPlan(item, size: 42),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.title,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: K.title,
                            ),
                            const SizedBox(height: 2),
                            Text(
                              trackerHeadline(item, today),
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: K.small.copyWith(
                                color: trackerStatusColor(status),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (item.amount > 0) ...[
                        const SizedBox(width: K.s3),
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            MoneyLabel(
                              trackerAmount(item.amount, show: show),
                              style: K.amount,
                            ),
                            const SizedBox(height: 2),
                            if (cadenceLabel(item) case final label?)
                              Text(label, style: K.small),
                          ],
                        ),
                      ],
                    ],
                  ),
                  if (stock != null && status != TrackerStatus.stopped) ...[
                    const SizedBox(height: K.s2),
                    StockMeter(stock, today: today),
                  ],
                  if (action != null) ...[
                    const SizedBox(height: K.s2),
                    action!,
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A row that can be finished here, without opening it first.
class _AttentionRow extends ConsumerWidget {
  const _AttentionRow(this.item, this.today, {required this.show});
  final PlannerItem item;
  final DateTime today;
  final bool show;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _TrackerRow(
    item,
    today,
    show: show,
    action: RowActions(
      strong: const {
        TrackerStatus.overdue,
        TrackerStatus.soon,
      }.contains(item.trackerStatus(today)),
      children: [
        TextButton(
          onPressed: () => runTrackerAction(context, ref, item),
          child: Text(trackerActionLabel(item, today)),
        ),
      ],
    ),
  );
}

class _FoundRow extends StatelessWidget {
  const _FoundRow(this.found, {required this.show});
  final FoundPayment found;
  final bool show;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: K.rowPad, vertical: K.s2),
    child: Row(
      children: [
        ServiceLogo(
          preset: PaymentPreset.subscription,
          service: serviceForTitle(found.title),
          size: 42,
        ),
        const SizedBox(width: K.s3),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                found.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: K.title,
              ),
              MoneyLabel(
                '${trackerAmount(found.amount, show: show)}, '
                'paid ${found.times} times',
                style: K.small,
              ),
            ],
          ),
        ),
        RowActions(
          children: [
            TextButton(
              onPressed: () => pushPage(context, TrackerForm(found: found)),
              child: const Text('Track'),
            ),
          ],
        ),
      ],
    ),
  );
}
