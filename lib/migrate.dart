import 'dart:io';

import 'package:sqflite_common/sqlite_api.dart';

import 'store.dart';

/// Copies logs out of the database that early versions used, then sets it
/// aside as a backup. Does nothing if there is none.
Future<void> migrateDatabase(
  DatabaseFactory factory,
  String path,
  LogStore store,
) async {
  if (!await File(path).exists()) return;
  final db = await factory.openDatabase(path);
  try {
    for (final chat in await db.query('chats', orderBy: 'id')) {
      final rows = await db.query(
        'entries',
        where: 'chat_id = ?',
        whereArgs: [chat['id']],
        orderBy: 'at, id',
      );
      await store.importLog(chat['name'] as String, [
        for (final row in rows)
          (
            at: DateTime.fromMillisecondsSinceEpoch(row['at'] as int),
            body: row['body'] as String,
          ),
      ]);
    }
  } finally {
    await db.close();
  }
  await File(path).rename('$path.old');
}
