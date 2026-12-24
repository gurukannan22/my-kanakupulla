import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../domain/planner.dart';
import '../../../domain/tracked_plan.dart';
import '../../common/app_services.dart';
import '../../common/book_scope.dart';
import '../../common/full_date.dart';
import '../../common/push_page.dart';
import 'tracker_form.dart';
import 'tracker_payment_sheet.dart';

/// The one thing to do next for [item], such as "Mark as paid".
String trackerActionLabel(PlannerItem item, DateTime today) =>
    switch (item.trackerStatus(today)) {
      TrackerStatus.dateNeeded => 'Add the date',
      TrackerStatus.stopped => 'Start again',
      _ when item.payment.stock != null => 'I bought more',
      _ when _free(item) => 'Renewed',
      _ => 'Mark as paid',
    };

bool _free(PlannerItem item) =>
    item.amount == 0 && item.trackerKind == TrackerKind.renewal;

/// Does what [trackerActionLabel] says.
Future<void> runTrackerAction(
  BuildContext context,
  WidgetRef ref,
  PlannerItem item,
) async {
  final today = DateUtils.dateOnly(DateTime.now());
  switch (item.trackerStatus(today)) {
    case TrackerStatus.dateNeeded:
      editTracked(context, item);
    case TrackerStatus.stopped:
      stopTracked(ref, item, stopped: false);
    case _ when _free(item):
      skipTracked(context, ref, item);
    case _:
      if (!await payTracked(context, item) || !context.mounted) return;
      final next = _stored(ref, item);
      _say(
        context,
        next == null || next.done
            ? 'Payment saved.'
            : 'Payment saved. Next: ${fullDate(next.date!)}.',
      );
  }
}

void editTracked(BuildContext context, PlannerItem item) =>
    pushPage(context, TrackerForm(existing: item));

/// Moves to the next date without a payment. A one-time item has no next
/// date, so its form opens instead.
void skipTracked(BuildContext context, WidgetRef ref, PlannerItem item) {
  if (!item.repeats) return editTracked(context, item);
  final app = ref.read(bookStateProvider).controller;
  if (!app.advancePlan(item)) return;
  final next = _stored(ref, item);
  if (next != null) syncTrackerReminder(ref, next);
  _say(
    context,
    next == null || next.done
        ? 'Finished.'
        : 'Moved to ${fullDate(next.date!)}. No payment added.',
  );
}

void stopTracked(WidgetRef ref, PlannerItem item, {required bool stopped}) {
  ref.read(bookStateProvider).controller.setPlanStopped(item, stopped: stopped);
  final next = _stored(ref, item);
  if (next != null) syncTrackerReminder(ref, next);
}

void syncTrackerReminder(WidgetRef ref, PlannerItem item) {
  final device = ref.read(deviceServicesProvider);
  if (item.done || item.payment.remindDays == null) {
    device?.cancelReminder(item).ignore();
  } else {
    device?.scheduleReminder(item).ignore();
  }
}

PlannerItem? _stored(WidgetRef ref, PlannerItem item) => ref
    .read(bookStateProvider)
    .controller
    .items
    .where((i) => i.id == item.id)
    .firstOrNull;

void _say(BuildContext context, String text) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(text)));
