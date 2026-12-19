import 'dart:convert';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import 'models.dart';
import 'store.dart';

/// One row per entry of [entries] (newest first), oldest first, with the columns Date, Time, Log, Entry.
///
/// Dates and times are ISO formatted, which spreadsheets recognise whatever
/// their locale.
String entriesToCsv(Iterable<Entry> entries, Map<int, String> chatNames) {
  final date = DateFormat('yyyy-MM-dd', 'en_US');
  final time = DateFormat('HH:mm', 'en_US');
  // Stable, so entries of the same minute stay in order.
  final sorted = entries.toList().reversed.toList();
  mergeSort(sorted, compare: (a, b) => a.at.compareTo(b.at));
  final rows = [
    ['Date', 'Time', 'Log', 'Entry'],
    for (final e in sorted)
      [date.format(e.at), time.format(e.at), chatNames[e.chatId]!, e.body],
  ];
  return rows.map((row) => '${row.map(_field).join(',')}\r\n').join();
}

String _field(String value) => value.contains(RegExp('[",\r\n]'))
    ? '"${value.replaceAll('"', '""')}"'
    : value;

/// For example "leg-day-2026-12-18.csv".
String exportFileName(String name, DateTime day) {
  final slug = name
      .toLowerCase()
      .replaceAll(RegExp(r'[^\p{L}\p{N}]+', unicode: true), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  final date = DateFormat('yyyy-MM-dd', 'en_US').format(day);
  return '${slug.isEmpty ? 'log' : slug}-$date.csv';
}

/// Asks where to save, then writes [chat], or every log if null, as CSV.
Future<void> exportCsv(
  BuildContext context,
  LogStore store, {
  Chat? chat,
}) async {
  final messenger = ScaffoldMessenger.of(context);
  void say(String message) => messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message)));

  try {
    final entries = await store.entries(chatId: chat?.id);
    if (entries.isEmpty) return say('Nothing to export yet');
    final csv = entriesToCsv(entries, {
      for (final c in store.chats) c.id: c.name,
    });
    final saved = await FilePicker.saveFile(
      dialogTitle: 'Export CSV',
      fileName: exportFileName(chat?.name ?? 'log-chat', DateTime.now()),
      // Excel only reads a CSV as UTF-8 if it starts with a byte order mark.
      bytes: utf8.encode('\uFEFF$csv'),
      mimeType: 'text/csv',
    );
    if (saved == null) return; // Cancelled.
    final n = entries.length;
    say('Exported ${n == 1 ? '1 entry' : '$n entries'}');
  } catch (error, stack) {
    debugPrint('Export failed: $error\n$stack');
    say('Export failed: $error');
  }
}
