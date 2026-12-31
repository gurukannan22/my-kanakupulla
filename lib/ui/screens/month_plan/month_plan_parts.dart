part of 'month_plan_screen.dart';

extension on MonthPart {
  Color get color => switch (this) {
    MonthPart.moneyIn => K.pick(
      const Color(0xff5cc592),
      const Color(0xff2f9461),
    ),
    MonthPart.mustPay => K.pick(
      const Color(0xff8fa6c4),
      const Color(0xff33475f),
    ),
    MonthPart.setAside => K.pick(
      const Color(0xffe787a5),
      const Color(0xffc8456f),
    ),
    MonthPart.everyday => K.pick(
      const Color(0xffe2a548),
      const Color(0xffca871f),
    ),
  };

  String get label => switch (this) {
    MonthPart.moneyIn => 'Money in',
    MonthPart.mustPay => 'Must pay',
    MonthPart.setAside => 'Set aside',
    MonthPart.everyday => 'Everyday',
  };
}

int _planned(MonthTotals t) => t.mustPay + t.setAside + t.everyday;

class _PlanFigure extends StatelessWidget {
  const _PlanFigure(this.view, {required this.shown});
  final MonthPlanView view;
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final totals = view.totals, left = view.left;
    final planned = view.planned;
    return HeaderFigure(
      label: switch ((left < 0 && shown, view.past)) {
        (true, true) => 'More went out than came in',
        (true, false) => 'Short after everything planned',
        (false, true) => 'Left at the end',
        (false, false) => 'Left after everything planned',
      },
      figure: shown
          ? AnimatedMoney(left.abs(), style: K.heroAmount)
          : Text(K.masked, style: K.heroAmount),
      note: !shown
          ? null
          : view.past && planned != null
          ? switch (leftOf(planned)) {
              final was when was < 0 =>
                'You planned to be ${money(-was)} short',
              final was => 'You planned to have ${money(was)} left',
            }
          : '${money(totals.moneyIn)} in, ${money(_planned(totals))} '
                '${view.past ? 'out' : 'planned'}',
    );
  }
}

/// Where the money goes, with what is left at the end.
class _PlanBar extends StatelessWidget {
  const _PlanBar(this.totals);
  final MonthTotals totals;

  @override
  Widget build(BuildContext context) {
    final parts = [
      (totals.mustPay, MonthPart.mustPay.color),
      (totals.setAside, MonthPart.setAside.color),
      (totals.everyday, MonthPart.everyday.color),
      (leftOf(totals), MonthPart.moneyIn.color),
    ].where((p) => p.$1 > 0).toList();
    final all = parts.fold(0, (sum, p) => sum + p.$1);
    return ExcludeSemantics(
      child: Padding(
        padding: EdgeInsets.symmetric(horizontal: RowInset.of(context)),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(K.rPill),
          child: SizedBox(
            height: 12,
            child: parts.isEmpty
                ? ColoredBox(color: K.track)
                : Row(
                    children: [
                      for (final (i, (amount, color)) in parts.indexed) ...[
                        if (i > 0) const SizedBox(width: 3),
                        Expanded(
                          // A small share is still seen.
                          flex: (amount * 1000 / all).ceil().clamp(12, 1000),
                          child: ColoredBox(
                            color: color,
                            child: const SizedBox.expand(),
                          ),
                        ),
                      ],
                    ],
                  ),
          ),
        ),
      ),
    );
  }
}

/// What each colour of the bar stands for, two across.
class _PlanKey extends StatelessWidget {
  const _PlanKey(this.totals, {required this.shown});
  final MonthTotals totals;
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final left = leftOf(totals);
    Widget item(String label, int amount, Color color) => Semantics(
      container: true,
      child: Row(
        children: [
          _Dot(color),
          const SizedBox(width: K.s2),
          Text(label, style: K.small),
          const SizedBox(width: K.s1),
          Expanded(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: AlignmentDirectional.centerEnd,
              child: Text(
                shown ? money(amount) : K.masked,
                style: K.small.copyWith(
                  color: K.text,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
    final items = [
      item('Must pay', totals.mustPay, MonthPart.mustPay.color),
      item('Set aside', totals.setAside, MonthPart.setAside.color),
      item('Everyday', totals.everyday, MonthPart.everyday.color),
      item(
        left < 0 && shown ? 'Short' : 'Left',
        left.abs(),
        left < 0 && shown ? K.destructive : MonthPart.moneyIn.color,
      ),
    ];
    return Padding(
      padding: EdgeInsets.symmetric(horizontal: RowInset.of(context)),
      child: LayoutBuilder(
        builder: (context, box) {
          final one = AdaptivePair.isLarge(context) || box.maxWidth < 300;
          return Wrap(
            spacing: K.s5,
            runSpacing: K.s2,
            children: [
              for (final child in items)
                SizedBox(
                  width: one ? box.maxWidth : (box.maxWidth - K.s5) / 2,
                  child: child,
                ),
            ],
          );
        },
      ),
    );
  }
}

class _Dot extends StatelessWidget {
  const _Dot(this.color);
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 10,
    height: 10,
    decoration: BoxDecoration(
      color: color,
      borderRadius: BorderRadius.circular(K.rBar),
    ),
  );
}

class _PartTitle extends StatelessWidget {
  const _PartTitle(this.part, this.view, {required this.shown});
  final MonthPart part;
  final MonthPlanView view;
  final bool shown;

  @override
  Widget build(BuildContext context) {
    final was = switch (view.planned) {
      final t? when view.past => switch (part) {
        MonthPart.moneyIn => t.moneyIn,
        MonthPart.mustPay => t.mustPay,
        MonthPart.setAside => t.setAside,
        MonthPart.everyday => t.everyday,
      },
      _ => null,
    };
    return Padding(
      padding: EdgeInsets.symmetric(
        horizontal: RowInset.of(context),
        vertical: K.s2,
      ),
      child: AdaptivePair(
        primary: Row(
          children: [
            if (part != MonthPart.moneyIn) ...[
              _Dot(part.color),
              const SizedBox(width: 10),
            ],
            Flexible(
              child: Semantics(
                header: true,
                child: Text(
                  part == MonthPart.everyday ? 'Everyday spending' : part.label,
                  style: K.h3,
                ),
              ),
            ),
          ],
        ),
        secondary: Column(
          crossAxisAlignment: AdaptivePair.isLarge(context)
              ? CrossAxisAlignment.start
              : CrossAxisAlignment.end,
          children: [
            Text(shown ? money(view.total(part)) : K.masked, style: K.h3),
            if (was != null && shown)
              Text('Planned ${money(was)}', style: K.small),
          ],
        ),
      ),
    );
  }
}

class _LineRow extends StatelessWidget {
  const _LineRow(
    this.line, {
    required this.view,
    required this.shown,
    required this.onTap,
  });
  final MonthLine line;
  final MonthPlanView view;
  final bool shown;
  final VoidCallback? onTap;

  /// When it happens, or what it adds up.
  String get _about {
    final day = line.day;
    if (line.part == MonthPart.everyday) {
      if (view.current && shown) return '${money(line.done)} spent';
      return line.title == 'Other spending'
          ? 'Outside your budgets'
          : 'Paid from bank or cash';
    }
    if (line.count > 1) return '${line.count} this month';
    if (day == null) return line.done > 0 ? '' : 'Any day';
    if (line.settled) return dayMonth(day);
    if (line.kind == MonthLineKind.goal) return 'Goal';
    if (line.part == MonthPart.moneyIn) return 'Around ${dayMonth(day)}';
    if (day.isBefore(localDay(DateTime.now()))) {
      return 'Was due ${dayMonth(day)}';
    }
    return line.part == MonthPart.mustPay
        ? 'Due ${dayMonth(day)}'
        : dayMonth(day);
  }

  ({String words, bool done}) get _state {
    if (line.part == MonthPart.everyday) {
      if (view.past) return (words: 'Spent', done: false);
      if (!view.current) return (words: 'Planned', done: false);
      return line.done > (line.changedTo ?? line.usual)
          ? (words: 'Spent', done: false)
          : (words: 'Left to spend', done: false);
    }
    if (line.settled) {
      return (
        words: switch (line.part) {
          MonthPart.moneyIn => 'Received',
          MonthPart.setAside => 'Moved',
          _ => 'Paid',
        },
        done: true,
      );
    }
    if (line.done > 0 && shown) {
      return (
        words:
            '${money(line.done)} ${switch (line.part) {
              MonthPart.moneyIn => 'received',
              MonthPart.setAside => 'moved',
              _ => 'paid',
            }}',
        done: false,
      );
    }
    if (line.changedTo != null) return (words: 'Your amount', done: false);
    return (
      words: switch (line.part) {
        MonthPart.moneyIn => 'Expected',
        MonthPart.setAside when line.estimated => 'Suggested',
        MonthPart.setAside => 'To move',
        _ when line.estimated => 'Estimate',
        _ => 'To pay',
      },
      done: false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final large = AdaptivePair.isLarge(context);
    final (:words, :done) = _state;
    final figure = view.current && words == 'Left to spend'
        ? line.amount - line.done
        : line.amount;
    final about = _about;
    final row = Padding(
      padding: EdgeInsets.symmetric(
        horizontal: RowInset.of(context),
        vertical: K.s2,
      ),
      child: Row(
        children: [
          _LineIcon(line),
          const SizedBox(width: 14),
          Expanded(
            child: AdaptivePair(
              primary: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(line.title, style: K.title),
                  if (about.isNotEmpty) Text(about, style: K.small),
                ],
              ),
              secondary: Column(
                crossAxisAlignment: large
                    ? CrossAxisAlignment.start
                    : CrossAxisAlignment.end,
                children: [
                  Text(shown ? money(figure) : K.masked, style: K.title),
                  Text.rich(
                    TextSpan(
                      children: [
                        if (done) ...[
                          WidgetSpan(
                            alignment: PlaceholderAlignment.middle,
                            child: Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: K.positive,
                            ),
                          ),
                          const TextSpan(text: ' '),
                        ],
                        TextSpan(text: words),
                      ],
                    ),
                    textAlign: large ? TextAlign.start : TextAlign.end,
                    style: K.small.copyWith(color: done ? K.positive : null),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return MergeSemantics(child: row);
    return Semantics(
      button: true,
      hint: line.incomeId == null ? 'Try a change' : 'Edit',
      child: PressInk(
        borderRadius: BorderRadius.circular(K.rSm),
        onTap: onTap,
        child: row,
      ),
    );
  }
}

class _LineIcon extends ConsumerWidget {
  const _LineIcon(this.line);
  final MonthLine line;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (line.accountId case final id?) {
      final account = ref
          .watch(bookStateProvider)
          .controller
          .accounts
          .where((a) => a.id == id)
          .firstOrNull;
      if (account != null) return AccountBadge(account, size: 42);
    }
    if (line.category case final category? when category.isNotEmpty) {
      return CategoryCircle(category);
    }
    final (icon, color) = switch (line.kind) {
      MonthLineKind.income => (
        Icons.payments_outlined,
        const Color(0xff2f9461),
      ),
      MonthLineKind.trackers => (
        AppFeature.trackers.icon,
        AppFeature.trackers.color,
      ),
      MonthLineKind.pledge => (
        AppFeature.goldLoans.icon,
        AppFeature.goldLoans.color,
      ),
      MonthLineKind.person => (AppFeature.debts.icon, AppFeature.debts.color),
      MonthLineKind.card => (accountIcon('card'), solidTone(K.blue)),
      MonthLineKind.loan => (accountIcon('loan'), solidTone(K.blue)),
      MonthLineKind.goal => (AppFeature.goals.icon, AppFeature.goals.color),
      MonthLineKind.investment => (
        accountIcon('invest'),
        const Color(0xff2f9461),
      ),
      MonthLineKind.bill => (AppFeature.bills.icon, AppFeature.bills.color),
      MonthLineKind.budgets => (
        AppFeature.budgets.icon,
        AppFeature.budgets.color,
      ),
      MonthLineKind.everyday => (
        Icons.shopping_basket_outlined,
        AppFeature.budgets.color,
      ),
    };
    return CircleAvatar(
      radius: 21,
      backgroundColor: menuTileFill(color),
      child: Icon(icon, size: 22, color: Colors.white),
    );
  }
}

/// The first account that runs out before a payment, with the way to Dues.
class _ShortNotice extends StatelessWidget {
  const _ShortNotice(this.short);
  final ({String account, String payment, int amount, DateTime day}) short;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    child: PressInk(
      borderRadius: BorderRadius.circular(K.rSm),
      onTap: () => pushPage<void>(context, const DuesScreen()),
      child: Notice(
        '${short.account} is ${money(short.amount)} short for '
        '${short.payment} on ${dayMonth(short.day)}. See dues.',
        tone: K.noticeWarn,
        icon: Icons.event_busy_outlined,
      ),
    ),
  );
}
