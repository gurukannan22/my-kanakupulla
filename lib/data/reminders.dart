import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import '../domain/planner.dart';

final _notifications = FlutterLocalNotificationsPlugin();
int _id(PlannerItem item) =>
    item.id.codeUnits.fold(17, (h, c) => (h * 31 + c) & 0x7fffffff);
Future<void> cancelReminder(PlannerItem item) =>
    _notifications.cancel(id: _id(item));
Future<bool> remind(PlannerItem item) async {
  await _notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
  );
  final allowed = await _notifications
      .resolvePlatformSpecificImplementation<
        AndroidFlutterLocalNotificationsPlugin
      >()
      ?.requestNotificationsPermission();
  if (allowed != true) return false;
  zones.initializeTimeZones();
  final zone = tz.getLocation(
    (await FlutterTimezone.getLocalTimezone()).identifier,
  );
  final date = item.date!;
  final when = tz.TZDateTime(zone, date.year, date.month, date.day, 9);
  if (!when.isAfter(tz.TZDateTime.now(zone))) return false;
  await _notifications.zonedSchedule(
    id: _id(item),
    scheduledDate: when,
    title: 'Kanakupulla reminder',
    body: 'Open your planner to review an upcoming item.',
    notificationDetails: const NotificationDetails(
      android: AndroidNotificationDetails('planner', 'Planning reminders'),
    ),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
  );
  return true;
}
