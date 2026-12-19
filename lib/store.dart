import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import 'log_file.dart';
import 'models.dart';

/// A change that could not be made, with a [message] fit to show.
class StoreException implements Exception {
  const StoreException(this.message);

  final String message;

  @override
  String toString() => message;
}

class _Log {
  _Log(this.id, this.name);

  final int id;
  String name;
  String? text;

  /// In file order, alongside [positions].
  List<Entry> entries = const [];
  List<FileEntry> positions = const [];
  DateTime usedAt = DateTime(0);
}

/// Markdown files that commonly sit in a repository and aren't logs.
const _notLogs = {'readme', 'claude', 'agents'};

/// A folder with one Markdown file per log; see log_file.dart for the format.
///
/// The files are the only copy of the data and others may edit them at any
/// time, so every change starts from what is on disk. Notifies listeners after
/// every change, whoever made it.
class LogStore extends ChangeNotifier {
  LogStore._(this._folder, this._hasAccess);

  String _folder;
  String get folder => _folder;

  /// Whether the system lets us read the folder.
  final Future<bool> Function(String folder) _hasAccess;

  /// Why the folder can't be read, if it can't.
  String? error;

  /// All chats, most recently used first.
  List<Chat> chats = const [];

  /// Unsent text per chat id, kept while the app is running.
  final Map<int, String> drafts = {};

  var _logs = <_Log>[];

  /// Ids outlive the files, which git briefly removes to replace them.
  final _ids = <String, int>{};
  int _nextId = 1;

  StreamSubscription<FileSystemEvent>? _watch;
  Timer? _settle;
  bool _closed = false;

  static Future<LogStore> open(
    String folder, {
    Future<bool> Function(String folder)? hasAccess,
  }) async {
    final store = LogStore._(folder, hasAccess ?? (_) async => true);
    await store.reload();
    return store;
  }

  Future<void> close() async {
    _closed = true;
    _settle?.cancel();
    await _watch?.cancel();
  }

  /// Picks up changes made by anything else.
  Future<void> reload() async {
    final access = await _hasAccess(_folder);
    if (_closed) return;
    final oldError = error;
    var changed = false;
    try {
      if (!access) {
        throw const StoreException('Log Chat needs access to your files.');
      }
      _startWatching();
      final names = _names();
      final logs = <_Log>[];
      for (final name in names) {
        final log =
            _logs.where((l) => l.name == name).firstOrNull ??
            _Log(_ids[name] ??= _nextId++, name);
        try {
          changed |= _parse(log, _read(name));
        } on FileSystemException {
          if (_file(name).existsSync()) rethrow;
          continue; // Removed since it was listed.
        }
        logs.add(log);
      }
      changed |= logs.length != _logs.length;
      _logs = logs;
      error = null;
    } on StoreException catch (e) {
      _logs = [];
      error = e.message;
    } on FileSystemException catch (e) {
      _logs = [];
      error = _describe(e);
    }
    if (changed || error != oldError) _publish();
  }

  void _startWatching() {
    if (_watch != null || !FileSystemEntity.isWatchSupported) return;
    try {
      _watch = Directory(_folder).watch().listen(
        (_) {
          // Wait for a burst, such as a git checkout, to finish.
          _settle?.cancel();
          _settle = Timer(const Duration(milliseconds: 150), reload);
        },
        onError: (_) => _stopWatching(),
        onDone: _stopWatching,
      );
    } on FileSystemException {
      // Changes are still picked up when the app is next resumed.
    }
  }

  void _stopWatching() {
    _watch?.cancel();
    _watch = null;
  }

  List<String> _names([String? folder]) => [
    for (final item in Directory(folder ?? _folder).listSync())
      if (p.extension(item.path) == '.md' && item is! Directory)
        if (p.basenameWithoutExtension(item.path) case final name
            when !name.startsWith('.') &&
                !_notLogs.contains(name.toLowerCase()))
          name,
  ];

  File _file(String name, [String? folder]) =>
      File(p.join(folder ?? _folder, '$name.md'));

  String _read(String name) =>
      utf8.decode(_file(name).readAsBytesSync(), allowMalformed: true);

  /// Like [_read], but refuses text that writing back would damage.
  static String _readExactly(File file) {
    try {
      return utf8.decode(file.readAsBytesSync());
    } on FormatException {
      throw StoreException('${p.basename(file.path)} is not a UTF-8 text file');
    }
  }

  static void _write(File file, String text) {
    // Replace what a link points to, not the link.
    final path = file.existsSync()
        ? file.resolveSymbolicLinksSync()
        : file.path;
    final temp = File(p.join(p.dirname(path), '.${p.basename(path)}.tmp'));
    try {
      temp
        ..writeAsStringSync(text, flush: true)
        ..renameSync(path);
    } on FileSystemException {
      // Some Android storage refuses to rename over a file.
      if (temp.existsSync()) temp.deleteSync();
      File(path).writeAsStringSync(text, flush: true);
    }
  }

  /// Takes in [text], keeping the ids of entries that were already known.
  /// Returns whether anything changed.
  bool _parse(_Log log, String text) {
    if (log.text == text) return false;
    final known = <(DateTime, String), List<int>>{};
    for (final e in log.entries) {
      known.putIfAbsent((e.at, e.body), () => []).add(e.id);
    }
    log.text = text;
    log.positions = parseLog(text);
    log.entries = [
      for (final e in log.positions)
        Entry(
          id: switch (known[(e.at, e.body)]) {
            final ids? when ids.isNotEmpty => ids.removeAt(0),
            _ => _nextId++,
          },
          chatId: log.id,
          body: e.body,
          at: e.at,
        ),
    ];
    log.usedAt = log.entries.isEmpty
        ? _file(log.name).statSync().modified
        : _newestFirst(log.entries).first.at;
    return true;
  }

  /// Entries of the same minute are in file order, so the last is the newest.
  static List<Entry> _newestFirst(Iterable<Entry> entries) {
    final sorted = entries.toList().reversed.toList();
    mergeSort(sorted, compare: (a, b) => b.at.compareTo(a.at));
    return sorted;
  }

  void _publish() {
    chats = [
      for (final log in _logs)
        if (_newestFirst(log.entries) case final entries)
          Chat(
            id: log.id,
            name: log.name,
            usedAt: log.usedAt,
            firstAt: entries.lastOrNull?.at,
            lastAt: entries.firstOrNull?.at,
            lastBody: entries.firstOrNull?.body,
            entryCount: entries.length,
          ),
    ];
    chats.sort((a, b) {
      final byUse = b.usedAt.compareTo(a.usedAt);
      return byUse != 0 ? byUse : b.id.compareTo(a.id);
    });
    notifyListeners();
  }

  static String _describe(FileSystemException e) =>
      '${e.osError?.message ?? e.message}: ${e.path}';

  /// Runs a change to the files, then publishes it.
  Future<T> _change<T>(T Function() change) async {
    try {
      if (error case final error?) throw StoreException(error);
      final result = change();
      _publish();
      return result;
    } on FileSystemException catch (e) {
      throw StoreException(_describe(e));
    }
  }

  Chat? chat(int id) => chats.where((c) => c.id == id).firstOrNull;

  _Log _log(int id) =>
      _logs.where((l) => l.id == id).firstOrNull ??
      (throw const StoreException('That log no longer exists'));

  /// [name] as it can be used for a file on any system, or empty.
  static String cleanName(String name) {
    var clean = name
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), '-')
        .replaceAll(RegExp(r'^[.\s]+|[.\s]+$'), '');
    while (utf8.encode(clean).length > 200) {
      clean = String.fromCharCodes(clean.runes.take(clean.runes.length - 1));
    }
    return clean.trim();
  }

  /// Why a log can't be called [name], or null if it can.
  String? nameProblem(String name, {int? renaming}) {
    final clean = cleanName(name).toLowerCase();
    if (clean.isEmpty || _notLogs.contains(clean)) {
      return "A log can't have that name";
    }
    // Ignoring case, as Android and others do for file names.
    final taken = _logs.any(
      (l) => l.id != renaming && l.name.toLowerCase() == clean,
    );
    return taken ? 'You already have a log with that name' : null;
  }

  Future<int> addChat(String name) => _change(() => _addLog(name).id);

  _Log _addLog(String name) {
    if (nameProblem(name) case final problem?) throw StoreException(problem);
    final clean = cleanName(name);
    // Fails rather than empties a file that appeared in the meantime.
    _file(clean).createSync(exclusive: true);
    final log = _Log(_ids[clean] ??= _nextId++, clean);
    _parse(log, '');
    _logs.add(log);
    return log;
  }

  Future<void> renameChat(int id, String name) => _change(() {
    final log = _log(id);
    final clean = cleanName(name);
    if (clean == log.name) return;
    final problem = nameProblem(name, renaming: id);
    if (problem != null) throw StoreException(problem);
    final target = _file(clean);
    if (clean.toLowerCase() != log.name.toLowerCase() && target.existsSync()) {
      throw const StoreException('You already have a log with that name');
    }
    _file(log.name).renameSync(target.path);
    _ids.remove(log.name);
    _ids[clean] = id;
    log.name = clean;
  });

  /// Deletes the chat and everything logged to it.
  Future<void> deleteChat(int id) => _change(() {
    final log = _log(id);
    _file(log.name).deleteSync();
    _ids.remove(log.name);
    _logs.remove(log);
    drafts.remove(id);
  });

  /// Entries newest first, optionally limited to one chat and/or to bodies
  /// containing [query].
  Future<List<Entry>> entries({
    int? chatId,
    String query = '',
    int? limit,
  }) async {
    final wanted = query.toLowerCase();
    final found = _newestFirst([
      for (final log in _logs)
        if (chatId == null || log.id == chatId)
          for (final e in log.entries)
            if (e.body.toLowerCase().contains(wanted)) e,
    ]);
    return limit == null ? found : found.take(limit).toList();
  }

  static DateTime _minute(DateTime t) =>
      DateTime(t.year, t.month, t.day, t.hour, t.minute);

  static String _cleanBody(String body) => body
      .replaceAll(RegExp('\r\n?'), '\n')
      .replaceAll(RegExp(r'^[ \t]+$', multiLine: true), '')
      .trim();

  Future<int> addEntry(int chatId, String body, {DateTime? at}) => _change(() {
    final log = _log(chatId);
    _parse(log, _readExactly(_file(log.name)));
    final entry = Entry(
      id: _nextId++,
      chatId: chatId,
      body: _cleanBody(body),
      at: _minute(at ?? DateTime.now()),
    );
    _save(log, insertEntry(log.text!, entry.at, entry.body), [
      ...log.entries,
      entry,
    ]);
    return entry.id;
  });

  Future<void> updateEntry(int id, {String? body, DateTime? at}) => _change(() {
    final (log, i) = _find(id);
    final old = log.entries[i];
    final entry = Entry(
      id: id,
      chatId: old.chatId,
      body: body == null ? old.body : _cleanBody(body),
      at: at == null ? old.at : _minute(at),
    );
    final position = log.positions[i];
    final text = entry.at == old.at
        ? replaceBody(log.text!, position, entry.body)
        : insertEntry(removeEntry(log.text!, position), entry.at, entry.body);
    _save(log, text, [...log.entries]..[i] = entry);
  });

  Future<void> deleteEntry(int id) => _change(() {
    final (log, i) = _find(id);
    _save(
      log,
      removeEntry(log.text!, log.positions[i]),
      [...log.entries]..removeAt(i),
    );
  });

  /// The entry as it is on disk right now.
  (_Log, int) _find(int id) {
    for (final log in _logs) {
      if (!log.entries.any((e) => e.id == id)) continue;
      _parse(log, _readExactly(_file(log.name)));
      final i = log.entries.indexWhere((e) => e.id == id);
      if (i >= 0) return (log, i);
    }
    throw const StoreException('That entry was changed outside the app');
  }

  /// Writes [text]; [entries] are those expected in it, for their ids.
  void _save(_Log log, String text, List<Entry> entries) {
    _write(_file(log.name), text);
    log.entries = entries;
    _parse(log, text);
  }

  /// Adds whichever of [entries] the log called [name] doesn't have yet,
  /// creating it if needed. Safe to repeat.
  Future<void> importLog(
    String name,
    List<({DateTime at, String body})> entries,
  ) => _change(() {
    var clean = cleanName(name);
    if (clean.isEmpty || _notLogs.contains(clean.toLowerCase())) {
      clean = '$clean log'.trim();
    }
    final log =
        _logs
            .where((l) => l.name.toLowerCase() == clean.toLowerCase())
            .firstOrNull ??
        _addLog(clean);
    final old = _readExactly(_file(log.name));
    final text = _merge(old, entries);
    if (text != old) _write(_file(log.name), text);
    _parse(log, text);
  });

  static String _merge(
    String text,
    Iterable<({DateTime at, String body})> entries,
  ) {
    final present = [for (final e in parseLog(text)) (e.at, e.body)];
    for (final e in entries) {
      final (at, body) = (_minute(e.at), _cleanBody(e.body));
      if (!present.remove((at, body))) text = insertEntry(text, at, body);
    }
    return text;
  }

  /// Uses [folder] from now on. With [bringLogs] the current logs are copied
  /// there, joining any of the same name. The old files are left alone.
  Future<void> moveTo(String folder, {required bool bringLogs}) async {
    if (p.equals(folder, _folder)) return;
    try {
      final there = {
        for (final name in _names(folder)) name.toLowerCase(): name,
      };
      if (bringLogs) {
        for (final log in _logs) {
          final text = _readExactly(_file(log.name));
          final existing = there[log.name.toLowerCase()];
          if (existing == null) {
            _write(_file(log.name, folder), text);
          } else {
            final file = _file(existing, folder);
            final old = _readExactly(file);
            final merged = _merge(old, [
              for (final e in parseLog(text)) (at: e.at, body: e.body),
            ]);
            if (merged != old) _write(file, merged);
          }
        }
      }
    } on FileSystemException catch (e) {
      throw StoreException(_describe(e));
    }
    _stopWatching();
    _folder = folder;
    _logs = [];
    _publish();
    await reload();
  }
}
