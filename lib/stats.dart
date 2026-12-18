import 'models.dart';

/// Midnight at the start of [at]'s day.
DateTime dayOf(DateTime at) => DateTime(at.year, at.month, at.day);

/// Calendar days, so unaffected by days that are 23 or 25 hours long.
DateTime addDays(DateTime day, int days) =>
    DateTime(day.year, day.month, day.day + days);

Map<DateTime, List<Entry>> groupByDay(Iterable<Entry> entries) {
  final days = <DateTime, List<Entry>>{};
  for (final entry in entries) {
    days.putIfAbsent(dayOf(entry.at), () => []).add(entry);
  }
  return days;
}

/// Entries logged in each hour of the day, 0 to 23.
List<int> countByHour(Iterable<Entry> entries) {
  final hours = List.filled(24, 0);
  for (final entry in entries) {
    hours[entry.at.hour]++;
  }
  return hours;
}

/// Consecutive days with an entry, up to today. A day that isn't over yet
/// doesn't break the streak.
int currentStreak(Map<DateTime, List<Entry>> byDay, DateTime today) {
  var day = byDay.containsKey(today) ? today : addDays(today, -1);
  var streak = 0;
  while (byDay.containsKey(day)) {
    streak++;
    day = addDays(day, -1);
  }
  return streak;
}
