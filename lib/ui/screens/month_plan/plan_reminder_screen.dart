part of 'month_plan_screen.dart';

/// The day of the month to plan the next one on.
class PlanReminderScreen extends ConsumerStatefulWidget implements TintedPage {
  const PlanReminderScreen({super.key});

  @override
  Color pageTint(BuildContext context) => AppFeature.budgets.color;

  @override
  ConsumerState<PlanReminderScreen> createState() => _PlanReminderScreenState();
}

class _PlanReminderScreenState extends ConsumerState<PlanReminderScreen> {
  static const _usualDay = 25;
  bool _blocked = false;

  Future<void> _set(int? day) async {
    final app = ref.read(bookControllerProvider), now = DateTime.now();
    app.saveMonthPlans(app.monthPlans.withReminder(day, now));
    if (day == null) return setState(() => _blocked = false);
    final device = ref.read(deviceServicesProvider);
    // The next one is set now, which also asks to allow notifications. The
    // app sets the days after it when it closes.
    final next = app
        .reminderItems(now)
        .where(
          (i) =>
              i.id.startsWith(monthPlanReminderPrefix) &&
              reminderTime(i.date!).isAfter(now),
        )
        .firstOrNull;
    if (device == null || next == null) return;
    final set = await device.scheduleReminder(next);
    if (mounted) setState(() => _blocked = !set);
  }

  @override
  Widget build(BuildContext context) {
    final plans = ref.watch(bookStateProvider).controller.monthPlans;
    final day = plans.remindDay, now = DateTime.now();
    final next = plans
        .remindersFrom(now, days: 70)
        .where((r) => reminderTime(r.day).isAfter(now))
        .firstOrNull;
    return SubPage(
      title: 'Plan reminder',
      children: [
        SwitchListTile(
          contentPadding: const EdgeInsets.symmetric(horizontal: K.rowPad),
          title: Text('Remind me to plan', style: K.title),
          subtitle: Text('For the month ahead', style: K.small),
          value: day != null,
          onChanged: (on) => _set(on ? _usualDay : null),
        ),
        if (day != null) ...[
          const SizedBox(height: K.s3),
          const SectionTitle('Day of the month'),
          MonthDays(value: day, onSelected: _set),
          const SizedBox(height: K.s3),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('The ${_ordinal(day)}, at about 9 am', style: K.title),
                const SizedBox(height: 2),
                Text(
                  [
                    if (day > 28) 'A month without this day uses its last day.',
                    if (next != null)
                      'Next: ${dayMonth(next.day)}, to plan '
                          '${monthName(next.month.month)}.',
                  ].join(' '),
                  style: K.small,
                ),
              ],
            ),
          ),
          if (_blocked) ...[
            const SizedBox(height: K.s3),
            Notice(
              'Notifications are off for Kanakupulla. Allow them in your '
              'phone’s settings. The reminder still shows on Home.',
              tone: K.noticeWarn,
              icon: Icons.notifications_off_outlined,
            ),
          ],
          const SizedBox(height: K.s4),
          const SectionTitle('Until the plan is finished'),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: K.rowPad),
            child: Text(
              'It stays on Home and you get one notification a day. Both stop '
              'when you tap Finish plan.',
              style: K.body,
            ),
          ),
        ],
      ],
    );
  }
}
