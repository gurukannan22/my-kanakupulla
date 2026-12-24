import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import '../domain/planner.dart';
import '../domain/tracked_plan.dart';

final _notifications = FlutterLocalNotificationsPlugin();
int _id(PlannerItem item) =>
    item.id.codeUnits.fold(17, (h, c) => (h * 31 + c) & 0x7fffffff);
Future<void> cancelReminder(PlannerItem item) =>
    _notifications.cancel(id: _id(item));
Future<void> _start() async {
  await _notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
  );
  zones.initializeTimeZones();
}

AndroidFlutterLocalNotificationsPlugin? get _android => _notifications
    .resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin
    >();

Future<bool> remind(PlannerItem item) async {
  await _start();
  if (await _android?.requestNotificationsPermission() != true) return false;
  return _schedule(item);
}

/// Schedules every tracked item and pledge renewal that asks for a reminder.
/// Runs when the app opens, because a recorded payment moves the date and
/// Android drops alarms after an app update.
Future<void> syncReminders(List<PlannerItem> items) async {
  final wanted = items.where(
    (i) =>
        (i.isTracked || i.type == PlanType.loan) &&
        !i.done &&
        i.date != null &&
        i.payment.remindDays != null,
  );
  if (wanted.isEmpty) return;
  await _start();
  if (await _android?.areNotificationsEnabled() != true) return;
  for (final item in wanted) {
    await _schedule(item);
  }
}

Future<bool> _schedule(PlannerItem item) async {
  final zone = tz.getLocation(
    (await FlutterTimezone.getLocalTimezone()).identifier,
  );
  final now = tz.TZDateTime.now(zone);
  final when = reminderDays(item)
      .map((day) => tz.TZDateTime(zone, day.year, day.month, day.day, 9))
      .where((at) => at.isAfter(now))
      .firstOrNull;
  if (when == null) return false;
  await _notifications.zonedSchedule(
    id: _id(item),
    scheduledDate: when,
    title: 'Kanakupulla reminder',
    body: reminderText(item),
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails('planner', 'Planning reminders'),
    ),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
  );
  return true;
}
