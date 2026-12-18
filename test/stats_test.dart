import 'package:flutter_test/flutter_test.dart';
import 'package:log_chat/models.dart';
import 'package:log_chat/stats.dart';

void main() {
  Entry at(DateTime time) => Entry(id: 0, chatId: 0, body: '', at: time);
  final today = DateTime(2026, 12, 18);

  test('days are calendar days', () {
    expect(addDays(DateTime(2026, 3, 1), -1), DateTime(2026, 2, 28));
    // A year of them, so across both clock changes wherever this runs.
    final year = {for (var i = 0; i < 365; i++) addDays(today, -i)};
    expect(year, hasLength(365));
    expect(year.every((day) => day == dayOf(day)), isTrue);
  });

  test('entries group by local day and hour', () {
    final entries = [
      at(DateTime(2026, 12, 17, 23, 59)),
      at(DateTime(2026, 12, 18)),
      at(DateTime(2026, 12, 18, 23, 10)),
    ];
    final byDay = groupByDay(entries);
    expect(byDay[DateTime(2026, 12, 17)], hasLength(1));
    expect(byDay[today], hasLength(2));
    expect(countByHour(entries)[23], 2);
    expect(countByHour(entries)[0], 1);
  });

  test('a streak survives until today is over', () {
    int streak(List<int> daysAgo) => currentStreak(
      groupByDay([for (final n in daysAgo) at(addDays(today, -n))]),
      today,
    );
    expect(streak([0, 1, 2, 4]), 3);
    expect(streak([1, 2]), 2);
    expect(streak([2, 3]), 0);
    expect(streak([]), 0);
  });
}
