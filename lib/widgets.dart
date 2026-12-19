import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'store.dart';

/// "Today", "Yesterday", "Tuesday", "3 Dec" or "3 Dec 2024".
String dayLabel(DateTime day, {DateTime? now}) {
  final today = now ?? DateTime.now();
  // Compare in UTC so that daylight-saving days still count as whole days.
  final daysAgo = DateTime.utc(
    today.year,
    today.month,
    today.day,
  ).difference(DateTime.utc(day.year, day.month, day.day)).inDays;
  if (daysAgo == 0) return 'Today';
  if (daysAgo == 1) return 'Yesterday';
  if (daysAgo > 1 && daysAgo < 7) return DateFormat.EEEE().format(day);
  return DateFormat(day.year == today.year ? 'd MMM' : 'd MMM y').format(day);
}

/// Time of day in the device's 12/24-hour preference.
String timeLabel(BuildContext context, DateTime at) =>
    TimeOfDay.fromDateTime(at).format(context);

/// Asks for a date, then a time. Null if either is cancelled.
Future<DateTime?> pickDateTime(BuildContext context, DateTime initial) async {
  final now = DateTime.now();
  final date = await showDatePicker(
    context: context,
    initialDate: initial,
    firstDate: DateTime(1970),
    lastDate: initial.isAfter(now) ? initial : now,
  );
  if (date == null || !context.mounted) return null;
  final time = await showTimePicker(
    context: context,
    initialTime: TimeOfDay.fromDateTime(initial),
  );
  if (time == null) return null;
  return DateTime(date.year, date.month, date.day, time.hour, time.minute);
}

/// Makes a [change] to the store, showing why if it fails. Returns whether it
/// succeeded.
Future<bool> attempt(
  BuildContext context,
  Future<void> Function() change,
) async {
  final messenger = ScaffoldMessenger.of(context);
  try {
    await change();
    return true;
  } on StoreException catch (e) {
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(e.message)));
    return false;
  }
}
