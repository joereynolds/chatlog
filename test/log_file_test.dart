import 'package:flutter_test/flutter_test.dart';
import 'package:log_chat/log_file.dart';

void main() {
  test('reads entries and skips everything else', () {
    final entries = parseLog(
      '# Gym\n\n- 2026-01-02 07:05 Squat\n  Bench\n\n  Row\n\nNotes\n'
      '- buy chalk\n- 2026-02-30 07:05 no such day\n- 2026-01-02 25:00 x\n'
      '* 2026-01-03T08:00:59 seconds\n',
    );
    expect(entries.map((e) => (e.at, e.body)), [
      (DateTime(2026, 1, 2, 7, 5), 'Squat\nBench\n\nRow'),
      (DateTime(2026, 1, 3, 8), 'seconds'),
    ]);
  });

  test('entries go in by time', () {
    var text = '';
    for (final day in [2, 4, 3, 1]) {
      text = insertEntry(text, DateTime(2026, 1, day), '$day');
    }
    expect(parseLog(text).map((e) => e.body), ['1', '2', '3', '4']);
  });

  test('the first entry goes after a heading', () {
    expect(
      insertEntry('# Gym', DateTime(2026), 'a'),
      '# Gym\n\n- 2026-01-01 00:00 a\n',
    );
  });

  test('Windows line endings are kept', () {
    final text = insertEntry(
      '# Gym\r\n- 2026-01-01 00:00 a',
      DateTime(2026, 1, 2),
      'b\nc',
    );
    expect(
      text,
      '# Gym\r\n- 2026-01-01 00:00 a\r\n- 2026-01-02 00:00 b\r\n  c\r\n',
    );
    expect(parseLog(text).last.body, 'b\nc');
  });

  test('editing and removing leave the rest alone', () {
    const text = 'x\n- 2026-01-01 00:00 a\n  b\n\ny\n';
    final entry = parseLog(text).single;
    expect(replaceBody(text, entry, 'c'), 'x\n- 2026-01-01 00:00 c\n\ny\n');
    expect(removeEntry(text, entry), 'x\n\ny\n');
  });
}
