import 'package:flutter/foundation.dart';
import 'package:sqflite_common/sqlite_api.dart';

import 'models.dart';

/// Owns the database. Notifies listeners after every change.
class LogStore extends ChangeNotifier {
  LogStore._(this._db);

  final Database _db;

  /// All chats, most recently used first.
  List<Chat> chats = const [];

  /// Unsent text per chat id, kept while the app is running.
  final Map<int, String> drafts = {};

  static Future<LogStore> open(DatabaseFactory factory, String path) async {
    final db = await factory.openDatabase(
      path,
      options: OpenDatabaseOptions(
        version: 1,
        onConfigure: (db) => db.execute('PRAGMA foreign_keys = ON'),
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE chats (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              name TEXT NOT NULL,
              emoji TEXT NOT NULL,
              color INTEGER NOT NULL,
              created_at INTEGER NOT NULL
            )''');
          await db.execute('''
            CREATE TABLE entries (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              chat_id INTEGER NOT NULL REFERENCES chats(id) ON DELETE CASCADE,
              body TEXT NOT NULL,
              at INTEGER NOT NULL
            )''');
          await db.execute(
            'CREATE INDEX entries_by_chat ON entries(chat_id, at, id)',
          );
        },
      ),
    );
    final store = LogStore._(db);
    await store._refresh();
    return store;
  }

  Future<void> close() => _db.close();

  Future<void> _refresh() async {
    final rows = await _db.rawQuery('''
      SELECT c.*, e.body AS last_body, e.at AS last_at,
        (SELECT COUNT(*) FROM entries WHERE chat_id = c.id) AS entry_count
      FROM chats c
      LEFT JOIN entries e ON e.id = (
        SELECT id FROM entries WHERE chat_id = c.id
        ORDER BY at DESC, id DESC LIMIT 1
      )
      ORDER BY COALESCE(e.at, c.created_at) DESC, c.id DESC''');
    chats = rows.map(Chat.fromRow).toList();
    notifyListeners();
  }

  Chat? chat(int id) => chats.where((c) => c.id == id).firstOrNull;

  Future<int> addChat(String name) async {
    final id = await _db.insert('chats', {
      'name': name,
      // No longer shown, but the columns are required.
      'emoji': '',
      'color': 0,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
    await _refresh();
    return id;
  }

  Future<void> renameChat(int id, String name) async {
    await _db.update('chats', {'name': name}, where: 'id = ?', whereArgs: [id]);
    await _refresh();
  }

  /// Deletes the chat and everything logged to it.
  Future<void> deleteChat(int id) async {
    await _db.delete('chats', where: 'id = ?', whereArgs: [id]);
    drafts.remove(id);
    await _refresh();
  }

  /// Entries newest first, optionally limited to one chat and/or to bodies
  /// containing [query].
  Future<List<Entry>> entries({
    int? chatId,
    String query = '',
    int? limit,
  }) async {
    // instr() rather than LIKE, so % and _ in a search are literal.
    final rows = await _db.query(
      'entries',
      where: [
        if (chatId != null) 'chat_id = ?',
        if (query.isNotEmpty) 'instr(lower(body), lower(?)) > 0',
        '1',
      ].join(' AND '),
      whereArgs: [?chatId, if (query.isNotEmpty) query],
      orderBy: 'at DESC, id DESC',
      limit: limit,
    );
    return rows.map(Entry.fromRow).toList();
  }

  Future<int> addEntry(int chatId, String body, {DateTime? at}) async {
    final id = await _db.insert('entries', {
      'chat_id': chatId,
      'body': body,
      'at': (at ?? DateTime.now()).millisecondsSinceEpoch,
    });
    await _refresh();
    return id;
  }

  Future<void> updateEntry(int id, {String? body, DateTime? at}) async {
    await _db.update(
      'entries',
      {'body': ?body, 'at': ?at?.millisecondsSinceEpoch},
      where: 'id = ?',
      whereArgs: [id],
    );
    await _refresh();
  }

  Future<void> deleteEntry(int id) async {
    await _db.delete('entries', where: 'id = ?', whereArgs: [id]);
    await _refresh();
  }
}
