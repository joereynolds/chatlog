import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:log_chat/store.dart';
import 'package:log_chat/widgets.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  late LogStore store;

  setUp(() async {
    store = await LogStore.open(databaseFactoryFfi, inMemoryDatabasePath);
  });
  tearDown(() => store.close());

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
    final dir = await Directory.systemTemp.createTemp('log_chat_test');
    addTearDown(() => dir.delete(recursive: true));
    final path = '${dir.path}/log.db';
    final first = await LogStore.open(databaseFactoryFfi, path);
    await first.addEntry(await first.addChat('Gym'), 'kept');
    await first.close();
    final second = await LogStore.open(databaseFactoryFfi, path);
    expect(second.chats.single.lastBody, 'kept');
    await second.close();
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
