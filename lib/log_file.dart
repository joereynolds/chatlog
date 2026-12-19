/// The text format of a log: a Markdown list with one item per entry.
///
///     - 2026-12-18 07:05 20 min sit
///     - 2026-12-18 18:30 Squat 3x5
///       Bench 60kg
///
/// Further lines of an entry are indented by two spaces. Anything else in the
/// file (headings, notes) is ignored, and kept when entries change.
library;

/// An entry, and the lines [start] up to [end] it was read from.
typedef FileEntry = ({DateTime at, String body, int start, int end});

final _item = RegExp(
  r'^[-*] (\d{4})-(\d\d)-(\d\d)[ T](\d\d):(\d\d)(?::\d\d)?(?: (.*))?$',
);

/// Entries in file order.
List<FileEntry> parseLog(String text) {
  final lines = [
    for (final line in text.split('\n'))
      line.endsWith('\r') ? line.substring(0, line.length - 1) : line,
  ];
  final entries = <FileEntry>[];
  for (var i = 0; i < lines.length; i++) {
    final match = _item.firstMatch(lines[i]);
    final at = match == null ? null : _time(match);
    if (at == null) continue;
    final body = [match![6] ?? ''];
    var end = i + 1;
    for (var j = end; j < lines.length; j++) {
      final line = lines[j];
      if (line.trim().isEmpty) continue; // Only part of it if more follows.
      final indent = line.startsWith('\t')
          ? 1
          : (line.startsWith('  ') ? 2 : 0);
      if (indent == 0) break;
      while (end < j) {
        body.add('');
        end++;
      }
      body.add(line.substring(indent));
      end = j + 1;
    }
    entries.add((at: at, body: body.join('\n').trim(), start: i, end: end));
    i = end - 1;
  }
  return entries;
}

DateTime? _time(RegExpMatch match) {
  final [y, mo, d, h, mi] = [for (var g = 1; g <= 5; g++) int.parse(match[g]!)];
  final day = DateTime.utc(y, mo, d);
  if (day.month != mo || day.day != d || h > 23 || mi > 59) return null;
  return DateTime(y, mo, d, h, mi);
}

/// [text] with an entry added next to its neighbours in time.
String insertEntry(String text, DateTime at, String body) {
  final lines = text.isEmpty ? [''] : text.split('\n');
  if (lines.last.isNotEmpty) lines.add('');
  final entries = parseLog(text);
  FileEntry? before;
  for (final e in entries) {
    if (!e.at.isAfter(at) && (before == null || !e.at.isBefore(before.at))) {
      before = e;
    }
  }
  final added = _format(at, body, text);
  if (before != null) {
    // Only a last line without a line break can lack its "\r".
    if (text.contains('\r\n') && !lines[before.end - 1].endsWith('\r')) {
      lines[before.end - 1] += '\r';
    }
    lines.insertAll(before.end, added);
  } else if (entries.isNotEmpty) {
    lines.insertAll(entries.first.start, added);
  } else {
    final end = lines.length - 1;
    final gap = end > 0 && lines[end - 1].trim().isNotEmpty;
    lines.insertAll(end, [if (gap) '', ...added]);
  }
  return lines.join('\n');
}

String removeEntry(String text, FileEntry entry) =>
    (text.split('\n')..removeRange(entry.start, entry.end)).join('\n');

String replaceBody(String text, FileEntry entry, String body) =>
    (text.split('\n')
          ..replaceRange(entry.start, entry.end, _format(entry.at, body, text)))
        .join('\n');

List<String> _format(DateTime at, String body, String text) {
  final eol = text.contains('\r\n') ? '\r' : '';
  String pad(int n, [int width = 2]) => '$n'.padLeft(width, '0');
  final [first, ...rest] = body.split('\n');
  return [
    '- ${pad(at.year, 4)}-${pad(at.month)}-${pad(at.day)} '
        '${pad(at.hour)}:${pad(at.minute)} $first$eol',
    for (final line in rest) line.trim().isEmpty ? eol : '  $line$eol',
  ];
}
