import 'dart:async';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:log_chat/migrate.dart';
import 'package:log_chat/store.dart';
import 'package:log_chat/widgets.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late Directory dir;
  late LogStore store;

  File file(String name) => File('${dir.path}/$name.md');

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('log_chat_test');
    store = await LogStore.open(dir.path);
  });
  tearDown(() async {
    await store.close();
    await dir.delete(recursive: true);
  });

  test('entries are ordered by when they happened', () async {
    final gym = await store.addChat('Gym');
    await store.addEntry(gym, 'now', at: DateTime(2026, 1, 2));
    await store.addEntry(gym, 'backdated', at: DateTime(2026, 1, 1));
    final entries = await store.entries(chatId: gym);
    expect(entries.map((e) => e.body), ['now', 'backdated']);
    expect(store.chat(gym)!.lastBody, 'now');
    expect(store.chat(gym)!.entryCount, 2);
  });

  test('the most recently used chat comes first', () async {
    final gym = await store.addChat('Gym');
    final yoga = await store.addChat('Yoga');
    await store.addEntry(yoga, 'a', at: DateTime(2030, 1, 1));
    await store.addEntry(gym, 'b', at: DateTime(2030, 1, 2));
    expect(store.chats.map((c) => c.id), [gym, yoga]);
  });

  test('search ignores case and treats wildcards literally', () async {
    final gym = await store.addChat('Gym');
    await store.addEntry(gym, 'Squat at 80% max');
    await store.addEntry(gym, 'Bench');
    expect(await store.entries(query: 'sQUAT'), hasLength(1));
    expect(await store.entries(query: '%'), hasLength(1));
  });

  test('entries can be edited and moved independently', () async {
    final gym = await store.addChat('Gym');
    final at = DateTime(2026, 1, 1);
    final id = await store.addEntry(gym, 'a', at: at);
    await store.updateEntry(id, body: 'b');
    var entry = (await store.entries()).single;
    expect((entry.body, entry.at), ('b', at));
    await store.updateEntry(id, at: DateTime(2026, 2, 1));
    entry = (await store.entries()).single;
    expect((entry.body, entry.at), ('b', DateTime(2026, 2, 1)));
  });

  test('renaming a chat keeps its entries', () async {
    final gym = await store.addChat('Gym');
    await store.addEntry(gym, 'a');
    await store.renameChat(gym, 'Weights');
    expect(store.chats.single.name, 'Weights');
    expect(store.chats.single.entryCount, 1);
  });

  test('deleting a chat deletes only its entries', () async {
    final gym = await store.addChat('Gym');
    final yoga = await store.addChat('Yoga');
    await store.addEntry(gym, 'a');
    await store.addEntry(yoga, 'b');
    await store.deleteChat(gym);
    expect((await store.entries()).single.body, 'b');
  });

  test('logs survive a restart', () async {
    final gym = await store.addChat('Gym');
    await store.addEntry(
      gym,
      'kept\n\n- really',
      at: DateTime(2026, 1, 2, 7, 5),
    );
    expect(
      file('Gym').readAsStringSync(),
      '- 2026-01-02 07:05 kept\n\n  - really\n',
    );
    final second = await LogStore.open(dir.path);
    addTearDown(second.close);
    expect(second.chats.single.lastBody, 'kept\n\n- really');
  });

  test('changes by others show up by themselves, keeping ids', () async {
    final gym = await store.addChat('Gym');
    final id = await store.addEntry(gym, 'a', at: DateTime(2026));
    final changed = Completer<void>();
    store.addListener(() {
      if (store.chats.length == 2 && !changed.isCompleted) changed.complete();
    });
    file('Gym').writeAsStringSync(
      '# Plan\n- 2025-01-01 00:00 older\n- 2026-01-01 00:00 a\n',
    );
    file('Yoga').writeAsStringSync('- 2026-02-01 09:00 stretched');
    file('README').writeAsStringSync('- 2026-02-01 09:00 an example');
    await changed.future.timeout(const Duration(seconds: 5));
    final entries = await store.entries(chatId: gym);
    expect(entries.map((e) => e.body), ['a', 'older']);
    expect(entries.first.id, id);
  });

  test('a change starts from what is on disk', () async {
    final gym = await store.addChat('Gym');
    final id = await store.addEntry(gym, 'a', at: DateTime(2026));
    file('Gym').writeAsStringSync('# Plan\n- 2026-01-01 00:00 a\nnotes\n');
    await store.addEntry(gym, 'b', at: DateTime(2026, 1, 2));
    await store.updateEntry(id, body: 'c');
    expect(
      file('Gym').readAsStringSync(),
      '# Plan\n- 2026-01-01 00:00 c\n- 2026-01-02 00:00 b\nnotes\n',
    );
    file('Gym').writeAsStringSync('');
    await expectLater(
      store.updateEntry(id, body: 'd'),
      throwsA(isA<StoreException>()),
    );
    expect(file('Gym').readAsStringSync(), '');
  });

  test('text that is not UTF-8 is never rewritten', () async {
    file('Gym').writeAsBytesSync([0xff, 0xfe, 10]);
    await store.reload();
    await expectLater(
      store.addEntry(store.chats.single.id, 'a'),
      throwsA(isA<StoreException>()),
    );
    expect(file('Gym').readAsBytesSync(), [0xff, 0xfe, 10]);
  });

  test('names are made safe and unique', () async {
    final id = await store.addChat('Push/Pull');
    expect(store.chats.single.name, 'Push-Pull');
    await store.addChat('Gym');
    for (final name in ['gym', '..', 'README']) {
      await expectLater(store.addChat(name), throwsA(isA<StoreException>()));
      await expectLater(
        store.renameChat(id, name),
        throwsA(isA<StoreException>()),
      );
    }
    await store.renameChat(id, 'push-pull');
    expect(file('push-pull').existsSync(), isTrue);
  });

  test('a missing folder is reported, and recovers', () async {
    final path = '${dir.path}/later';
    final other = await LogStore.open(path);
    addTearDown(other.close);
    expect(other.error, isNotNull);
    await expectLater(other.addChat('Gym'), throwsA(isA<StoreException>()));
    Directory(path).createSync();
    await other.reload();
    expect(other.error, isNull);
  });

  test('moving folder combines logs of the same name', () async {
    final gym = await store.addChat('Gym');
    await store.addEntry(gym, 'both', at: DateTime(2026, 1, 1));
    await store.addEntry(gym, 'here', at: DateTime(2026, 1, 3));
    await store.addChat('Yoga');
    final there = Directory('${dir.path}/there')..createSync();
    File(
      '${there.path}/gym.md',
    ).writeAsStringSync('- 2026-01-01 00:00 both\n- 2026-01-02 00:00 there\n');
    await store.moveTo(there.path, bringLogs: true);
    expect(
      File('${there.path}/gym.md').readAsStringSync(),
      '- 2026-01-01 00:00 both\n- 2026-01-02 00:00 there\n'
      '- 2026-01-03 00:00 here\n',
    );
    expect(store.chats.map((c) => c.name), unorderedEquals(['gym', 'Yoga']));
    expect(file('Gym').existsSync(), isTrue);
  });

  test('the old database is migrated once and kept', () async {
    sqfliteFfiInit();
    final path = '${dir.path}/log_chat.db';
    final db = await databaseFactoryFfi.openDatabase(path);
    await db.execute('CREATE TABLE chats (id INTEGER PRIMARY KEY, name TEXT)');
    await db.execute(
      'CREATE TABLE entries '
      '(id INTEGER PRIMARY KEY, chat_id INTEGER, body TEXT, at INTEGER)',
    );
    await db.insert('chats', {'id': 1, 'name': 'Gym'});
    await db.insert('chats', {'id': 2, 'name': 'Empty'});
    for (final body in ['a\nb', 'same', 'same']) {
      await db.insert('entries', {
        'chat_id': 1,
        'body': body,
        'at': DateTime(2026, 1, 1, 8, 0, 30).millisecondsSinceEpoch,
      });
    }
    await db.close();
    await migrateDatabase(databaseFactoryFfi, path, store);
    await migrateDatabase(databaseFactoryFfi, path, store);
    expect(
      file('Gym').readAsStringSync(),
      '- 2026-01-01 08:00 a\n  b\n'
      '- 2026-01-01 08:00 same\n- 2026-01-01 08:00 same\n',
    );
    expect(file('Empty').existsSync(), isTrue);
    expect(File('$path.old').existsSync(), isTrue);
  });

  test('day labels', () {
    final now = DateTime(2026, 12, 18, 9);
    String label(DateTime day) => dayLabel(day, now: now);
    expect(label(DateTime(2026, 12, 18, 23)), 'Today');
    expect(label(DateTime(2026, 12, 17, 23)), 'Yesterday');
    expect(label(DateTime(2026, 12, 15)), 'Tuesday');
    expect(label(DateTime(2026, 12, 11)), '11 Dec');
    expect(label(DateTime(2025, 12, 18)), '18 Dec 2025');
  });
}
