// ignore_for_file: invalid_use_of_visible_for_testing_member

// Renders the README's screenshots from a made-up year of logs:
//   make screenshots
// Uses the Roboto and Material Icons fonts from the Flutter SDK's cache.

import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:log_chat/log_file.dart';
import 'package:log_chat/main.dart';
import 'package:log_chat/store.dart';

final _random = Random(7);

String _pick(List<String> from) => from[_random.nextInt(from.length)];

List<String> _some(List<String> from, int n) =>
    ([...from]..shuffle(_random)).take(n).toList();

String _climb() => [
  ..._some([
    'Green slab flash',
    'Orange overhang, 3rd go',
    'Purple crimps, so close',
    'Yellow dyno, 5 tries',
    'Pink comp problem flash',
    'Green arete, 2nd go',
    'Blue roof, fell at the last move',
    'Orange traverse, 2 repeats',
    'Black slab, finally!',
  ], 2 + _random.nextInt(2)),
  if (_random.nextInt(3) == 0)
    _pick(['Fingers are wrecked', 'Felt strong today', 'Busy but good fun']),
].join('\n');

String _gym() => _some([
  'Bench 3x8 ${50 + 5 * _random.nextInt(4)}kg',
  'Squat 5x5 ${70 + 5 * _random.nextInt(5)}kg',
  'Deadlift 3x5 ${90 + 5 * _random.nextInt(5)}kg',
  'Shoulder press 3x10 ${12 + 2 * _random.nextInt(3)}kg',
  'Pull ups 4x${6 + _random.nextInt(4)}',
  'Rows 3x10 ${40 + 5 * _random.nextInt(3)}kg',
], 3).join('\n');

String _stretch() => _pick([
  '10 mins, hips and hamstrings',
  '15 mins, shoulders',
  'Full body, 20 mins',
  'Forearms and wrists after climbing',
  '10 mins, neck and back',
  'Pancake and pigeon pose, 15 mins',
]);

/// Writes a year of logs up to [now], with a steady weekly routine and the
/// odd day, or week, off.
void _writeLogs(Directory dir, DateTime now) {
  final logs = {'Climbing': '', 'Gym': '', 'Stretching': ''};
  void add(String log, DateTime day, int hour, String body) {
    final at = DateTime(
      day.year,
      day.month,
      day.day,
      hour,
      _random.nextInt(60),
    );
    if (at.isBefore(now)) logs[log] = insertEntry(logs[log]!, at, body);
  }

  for (var ago = 364; ago >= 0; ago--) {
    final day = DateTime(now.year, now.month, now.day - ago);
    if (ago > 200 && ago < 209) continue; // A holiday.
    bool chance(double p) => _random.nextDouble() < p;
    final weekday = day.weekday;
    if (chance(switch (weekday) {
      DateTime.tuesday || DateTime.thursday => 0.8,
      DateTime.sunday => 0.6,
      _ => 0.04,
    })) {
      final hour = weekday == DateTime.sunday ? 12 : 18;
      add('Climbing', day, hour + _random.nextInt(2), _climb());
    }
    if (chance(switch (weekday) {
      DateTime.monday || DateTime.wednesday || DateTime.friday => 0.7,
      _ => 0.05,
    })) {
      add('Gym', day, 17 + _random.nextInt(3), _gym());
    }
    if (ago == 0 || chance(0.5)) {
      add('Stretching', day, chance(0.7) ? 7 : 21, _stretch());
    }
  }
  logs.forEach(
    (name, text) => File('${dir.path}/$name.md').writeAsStringSync(text),
  );
}

Future<void> _loadFonts() async {
  // The test runner lives in bin/cache/artifacts/engine/<platform>.
  final artifacts = File(Platform.resolvedExecutable).parent.parent.parent;
  Future<void> load(String family, List<String> files) async {
    final loader = FontLoader(family);
    for (final name in files) {
      final file = File('${artifacts.path}/material_fonts/$name');
      loader.addFont(
        Future.value(ByteData.sublistView(file.readAsBytesSync())),
      );
    }
    await loader.load();
  }

  await load('Roboto', [
    'Roboto-Regular.ttf',
    'Roboto-Medium.ttf',
    'Roboto-Bold.ttf',
  ]);
  await load('MaterialIcons', ['MaterialIcons-Regular.otf']);
}

void main() {
  testWidgets('README screenshots', (tester) async {
    await tester.runAsync(_loadFonts);
    // Tests draw shadows as solid black by default.
    debugDisableShadows = false;
    tester.view.physicalSize = const Size(786, 1660);
    tester.view.devicePixelRatio = 2;
    addTearDown(tester.view.reset);

    final dir = Directory.systemTemp.createTempSync('log_chat_shots');
    addTearDown(() => dir.deleteSync(recursive: true));
    _writeLogs(dir, DateTime.now());
    final store = (await tester.runAsync(() => LogStore.open(dir.path)))!;
    await tester.pumpWidget(LogChatApp(store: store));
    await tester.pumpAndSettle();

    Future<void> shot(String name) => expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('../docs/screenshots/$name.png'),
    );
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await shot('home');
    await tap(find.text('Climbing'));
    await shot('chat');
    await tap(find.byType(BackButton));
    await tap(find.byTooltip('Activity'));
    await shot('activity');
    await tap(find.text('Month'));
    final emptyDay = find.byWidgetPredicate(
      (w) => w is Tooltip && (w.message ?? '').endsWith('\nNothing logged'),
    );
    await tap(emptyDay.last);
    await tester.enterText(find.byType(TextField), 'Pull ups and a long hang');
    await tester.pumpAndSettle();
    await shot('quick-log');

    await tester.runAsync(store.close);
    debugDisableShadows = true;
  });
}
