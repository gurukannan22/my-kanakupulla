import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:timezone/data/latest.dart' as zones;
import 'package:timezone/timezone.dart' as tz;

import '../application/device_services.dart';
import '../domain/planner.dart';
import '../domain/reminder_plan.dart';
import '../domain/tracked_plan.dart';

final _notifications = FlutterLocalNotificationsPlugin();
const _paid = 'paid', _tomorrow = 'tomorrow';

int _hash(String text) =>
    text.codeUnits.fold(17, (h, c) => (h * 31 + c) & 0x7fffffff);

/// The first number is the one older versions used, so theirs is replaced.
int _id(String item, int slot) => _hash(slot == 0 ? item : '$item#$slot');
int _laterId(String item) => _hash('$item#later');

Future<void> cancelReminder(PlannerItem item) async {
  for (var slot = 0; slot < reminderSlots; slot++) {
    await _notifications.cancel(id: _id(item.id, slot));
  }
  await _notifications.cancel(id: _laterId(item.id));
}

Future<void>? _started;
Future<void> _start() => _started ??= _initialise().onError((e, s) {
  _started = null;
  Error.throwWithStackTrace(e!, s);
});

Future<void> _initialise() async {
  zones.initializeTimeZones();
  await _notifications.initialize(
    settings: const InitializationSettings(
      android: AndroidInitializationSettings('@mipmap/ic_launcher'),
    ),
    onDidReceiveNotificationResponse: _keepOpened,
    onDidReceiveBackgroundNotificationResponse: remindTomorrow,
  );
  final launch = await _notifications.getNotificationAppLaunchDetails();
  if (launch?.didNotificationLaunchApp == true) {
    if (launch!.notificationResponse case final response?) {
      _keepOpened(response);
    }
  }
}

OpenedReminder? _opened;
void _keepOpened(NotificationResponse response) {
  final tag = ReminderTag.decode(response.payload);
  if (tag == null) return;
  _opened = (id: tag.id, on: tag.on, pay: response.actionId == _paid);
}

/// The reminder that opened the app, once.
Future<OpenedReminder?> takeOpenedReminder() async {
  await _start();
  final opened = _opened;
  _opened = null;
  return opened;
}

/// Runs without the app when Tomorrow is tapped, so it reads no records.
@pragma('vm:entry-point')
Future<void> remindTomorrow(NotificationResponse response) async {
  final tag = ReminderTag.decode(response.payload);
  if (tag == null || response.actionId != _tomorrow) return;
  final now = DateTime.now();
  await _show(
    id: _laterId(tag.id),
    at: reminderTime(DateTime(now.year, now.month, now.day + 1)),
    text: 'You asked to be reminded about a payment today.',
    tag: tag,
    payable: true,
  );
}

AndroidFlutterLocalNotificationsPlugin? get _android => _notifications
    .resolvePlatformSpecificImplementation<
      AndroidFlutterLocalNotificationsPlugin
    >();

/// Sets the reminders of [item], asking for permission first. Without
/// `remindDays` it reminds once, on the date itself.
Future<bool> remind(PlannerItem item) async {
  await _start();
  if (await _android?.requestNotificationsPermission() != true) return false;
  final once = item.payment.remindDays == null;
  final coming = once
      ? [
          if (item.date case final date?)
            if (reminderTime(date).isAfter(DateTime.now()))
              (item: item, day: date, on: date, slot: 0),
        ]
      : planReminders([item], DateTime.now());
  for (final reminder in coming) {
    await _schedule(reminder, kept: once);
  }
  return coming.isNotEmpty;
}

/// Sets every reminder still to come and removes those no longer needed.
/// Runs when the app opens and closes, because a recorded payment moves the
/// date and Android drops alarms after an app update.
Future<void> syncReminders(List<PlannerItem> items) async {
  await _start();
  if (await _android?.areNotificationsEnabled() != true) return;
  final wanted = planReminders(items, DateTime.now());
  final ids = {for (final r in wanted) _id(r.item.id, r.slot)};
  final dates = {
    for (final i in items)
      if (!i.done) i.id: i.date,
  };
  for (final pending in await _notifications.pendingNotificationRequests()) {
    final tag = ReminderTag.decode(pending.payload);
    if (tag == null || tag.kept || ids.contains(pending.id)) continue;
    // A reminder put off to tomorrow stays until its payment is recorded.
    if (pending.id == _laterId(tag.id) && dates[tag.id] == tag.on) continue;
    await _notifications.cancel(id: pending.id);
  }
  for (final reminder in wanted) {
    await _schedule(reminder);
  }
}

Future<void> _schedule(PlannedReminder reminder, {bool kept = false}) => _show(
  id: _id(reminder.item.id, reminder.slot),
  at: reminderTime(reminder.day),
  text: reminderText(reminder.item),
  tag: ReminderTag(reminder.item.id, reminder.on, kept: kept),
  payable: canRecordFromReminder(reminder.item),
  card: reminder.item.type == PlanType.card,
);

Future<void> _show({
  required int id,
  required DateTime at,
  required String text,
  required ReminderTag tag,
  required bool payable,
  bool card = false,
}) async {
  await _notifications.zonedSchedule(
    id: id,
    scheduledDate: await _zoned(at),
    title: 'Kanakupulla reminder',
    body: text,
    payload: tag.encode(),
    notificationDetails: NotificationDetails(
      android: AndroidNotificationDetails(
        card ? 'cards' : 'planner',
        card ? 'Card payments' : 'Planning reminders',
        actions: [
          if (payable) ...const [
            AndroidNotificationAction(_paid, 'Paid', showsUserInterface: true),
            AndroidNotificationAction(_tomorrow, 'Tomorrow'),
          ],
        ],
      ),
    ),
    androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
  );
}

/// The phone's time zone, or the same moment in UTC where it can't be read.
Future<tz.TZDateTime> _zoned(DateTime at) async {
  zones.initializeTimeZones();
  try {
    final name = (await FlutterTimezone.getLocalTimezone()).identifier;
    return tz.TZDateTime.from(at, tz.getLocation(name));
  } catch (_) {
    return tz.TZDateTime.from(at, tz.UTC);
  }
}
