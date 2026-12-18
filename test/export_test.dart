import 'package:flutter_test/flutter_test.dart';
import 'package:log_chat/export.dart';
import 'package:log_chat/models.dart';

void main() {
  Entry entry(int id, int chatId, String body, DateTime at) =>
      Entry(id: id, chatId: chatId, body: body, at: at);

  test('one row per entry, oldest first', () {
    final csv = entriesToCsv(
      [
        entry(2, 2, 'V4', DateTime(2026, 12, 18, 18, 30)),
        entry(1, 1, '20 min', DateTime(2026, 1, 2, 7, 5)),
      ],
      {1: 'Meditation', 2: 'Bouldering'},
    );
    expect(
      csv,
      'Date,Time,Log,Entry\r\n'
      '2026-01-02,07:05,Meditation,20 min\r\n'
      '2026-12-18,18:30,Bouldering,V4\r\n',
    );
  });

  test('commas, quotes and line breaks are quoted', () {
    final csv = entriesToCsv(
      [entry(1, 1, 'Squat 3x5, "easy"\nBench', DateTime(2026))],
      {1: 'Gym, legs'},
    );
    expect(
      csv,
      'Date,Time,Log,Entry\r\n'
      '2026-01-01,00:00,"Gym, legs","Squat 3x5, ""easy""\nBench"\r\n',
    );
  });

  test('file names are safe', () {
    final day = DateTime(2026, 12, 8);
    expect(exportFileName('Leg day', day), 'leg-day-2026-12-08.csv');
    expect(exportFileName('../a\\b: Café?', day), 'a-b-café-2026-12-08.csv');
    expect(exportFileName('🧗', day), 'log-2026-12-08.csv');
  });
}
