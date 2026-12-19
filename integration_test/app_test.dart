import 'dart:convert';
import 'dart:io';
import 'dart:math';
import 'dart:ui' as ui;

import 'package:file_picker/file_picker.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:intl/intl.dart';
import 'package:log_chat/main.dart';
import 'package:log_chat/store.dart';

/// Pass --dart-define=SHOTS=/some/dir to save screenshots along the way.
const _shots = String.fromEnvironment('SHOTS');

/// Stands in for the system's save dialog, which a test cannot click.
class _FakeSaveDialog extends FilePickerPlatform {
  final saved = <String, String>{};

  @override
  Future<Uri?> saveFile({
    required String fileName,
    required Uint8List bytes,
    required String mimeType,
    String? dialogTitle,
    String? initialDirectory,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileSaving,
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async {
    if (_shots.isNotEmpty) {
      await File('$_shots/$fileName').writeAsBytes(bytes);
    }
    saved[fileName] = utf8.decode(bytes);
    return Uri.file('/$fileName');
  }
}

void main() {
  // Opening a menu mid-press makes Flutter cancel that press. The test binding
  // drops the cancellation unless device events are let through, leaving the
  // pressed bubble deaf to later taps.
  IntegrationTestWidgetsFlutterBinding.ensureInitialized()
          .shouldPropagateDevicePointerEvents =
      true;

  testWidgets('log, backdate, edit, search and delete', (tester) async {
    // Otherwise the desktop's own input method competes with enterText.
    tester.testTextInput.register();
    addTearDown(tester.testTextInput.unregister);

    final folder = await Directory.systemTemp.createTemp('log_chat_test');
    addTearDown(() => folder.delete(recursive: true));
    final store = await LogStore.open(folder.path);
    final boundary = GlobalKey();
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: LogChatApp(store: store),
      ),
    );

    Future<void> shot(String name) async {
      if (_shots.isEmpty) return;
      final render =
          boundary.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await render.toImage();
      final png = await image.toByteData(format: ui.ImageByteFormat.png);
      await File('$_shots/$name.png').writeAsBytes(png!.buffer.asUint8List());
    }

    /// Loading is asynchronous, so wait for the UI to follow.
    Future<void> until(Finder finder, {bool gone = false}) async {
      for (var i = 0; i < 100; i++) {
        await tester.pumpAndSettle();
        if (finder.evaluate().isEmpty == gone) return;
        await Future<void>.delayed(const Duration(milliseconds: 20));
      }
      fail('Timed out waiting for $finder (gone: $gone)');
    }

    Future<void> tap(Finder finder) async {
      await until(finder);
      await tester.tap(finder);
      await tester.pumpAndSettle();
    }

    await until(find.text('Add all four'));
    await shot('1-welcome');
    await tap(find.text('Add all four'));
    await until(find.text('Stretching'));

    final meditation = store.chats.firstWhere((c) => c.name == 'Meditation');
    await store.addEntry(
      meditation.id,
      '10 min, very restless',
      at: DateTime.now().subtract(const Duration(days: 1)),
    );

    // Send with Enter, as on a desktop.
    await tap(find.text('Meditation'));
    final composer = find.widgetWithText(TextField, 'Message Meditation');
    await tester.enterText(composer, '20 min sit. Calm.');
    await tester.sendKeyEvent(LogicalKeyboardKey.enter);
    await until(find.text('20 min sit. Calm.'));
    await until(find.text('2 entries'));
    expect(tester.widget<TextField>(composer).controller!.text, isEmpty);

    // Backdate using the pickers' defaults.
    await tap(find.byTooltip('Log for another time'));
    await tap(find.text('OK'));
    await tap(find.text('OK'));
    await until(find.byType(InputChip));
    expect(
      tester.widget<TextField>(composer).focusNode!.hasFocus,
      isTrue,
      reason: 'typing should carry on after picking a time',
    );
    await tester.enterText(
      composer,
      'Body scan before bed, about fifteen minutes, fell asleep halfway through',
    );
    await shot('2-chat');
    await tap(find.byTooltip('Send'));
    await until(find.text('3 entries'));
    await until(find.byType(InputChip), gone: true);

    // Edit through the long-press menu.
    await tester.longPress(find.text('20 min sit. Calm.'));
    await tap(find.text('Edit text'));
    await tester.enterText(
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.byType(TextField),
      ),
      '25 min sit',
    );
    await tap(find.text('Save'));
    await until(find.text('25 min sit'));

    // Delete and undo; right click opens the same menu.
    await tester.tap(
      find.text('25 min sit'),
      buttons: kSecondaryButton,
      kind: ui.PointerDeviceKind.mouse,
    );
    await tap(find.text('Delete'));
    await until(find.text('25 min sit'), gone: true);
    await tap(find.text('Undo'));
    await until(find.text('25 min sit'));
    await shot('3-chat');

    // Export this log, then (from the home screen) all of them.
    final dialog = _FakeSaveDialog();
    final realDialog = FilePickerPlatform.instance;
    FilePickerPlatform.instance = dialog;
    addTearDown(() => FilePickerPlatform.instance = realDialog);
    final gym = store.chats.firstWhere((c) => c.name == 'Gym');
    await store.addEntry(gym.id, 'Squat 3x5, "easy"\nBench 60kg 💪');
    await tap(find.byIcon(Icons.adaptive.more));
    await shot('6-chat-menu');
    await tap(find.text('Export CSV'));
    await until(find.text('Exported 3 entries'));
    await tap(find.byType(BackButton));
    await tap(find.byIcon(Icons.adaptive.more));
    await tap(find.text('Export all as CSV'));
    await until(find.text('Exported 4 entries'));
    final [one, all] = dialog.saved.entries.toList();
    expect(one.key, startsWith('meditation-'));
    expect(one.value, isNot(contains('Squat')));
    expect(all.key, startsWith('log-chat-'));
    expect(all.value, contains(',Gym,"Squat 3x5, ""easy""\nBench 60kg 💪"'));

    // Something else writes to a log, and it turns up by itself.
    await File(
      '${folder.path}/Bouldering.md',
    ).writeAsString('- 2026-01-01 18:30 Flashed a V4\n', mode: FileMode.append);
    await until(find.text('Flashed a V4'));
    await tap(find.byIcon(Icons.adaptive.more));
    await tap(find.text('Logs folder'));
    await until(find.text(folder.path));
    await shot('6b-folder');
    await tap(find.text('Close'));

    // Create a log of our own; it opens straight away.
    await tap(find.byTooltip('New log'));
    await tester.enterText(find.byType(TextField), 'Running');
    await shot('4-editor');
    await tap(find.text('Save'));
    await until(find.text('Nothing logged yet'));
    await tap(find.byType(BackButton));
    await until(find.text('Running'));
    await shot('5-home');

    // Search everything; a hit opens its chat filtered to the query.
    await tap(find.byTooltip('Search'));
    await tester.enterText(find.byType(TextField), 'restless');
    await tap(find.text('10 min, very restless'));
    await until(find.text('25 min sit'), gone: true);
    expect(find.text('10 min, very restless'), findsOneWidget);
    await tap(find.byType(BackButton));
    await until(find.text('25 min sit'));

    // Delete the whole log.
    await tap(find.byIcon(Icons.adaptive.more));
    await tap(find.text('Delete log'));
    await tap(find.text('Delete'));
    await until(find.text('Log Chat'), gone: true);
    await tap(find.byType(BackButton));
    await until(find.text('Running'));
    expect(find.text('Meditation'), findsNothing);

    // Chart a made-up year, at the size of a phone.
    final random = Random(1);
    final now = DateTime.now();
    const habits = {
      'Gym': (0.35, 18),
      'Bouldering': (0.2, 19),
      'Stretching': (0.5, 7),
      'Running': (0.25, 8),
    };
    for (var ago = 1; ago < 365; ago++) {
      for (final MapEntry(key: name, value: (chance, hour)) in habits.entries) {
        if (random.nextDouble() > chance) continue;
        await store.addEntry(
          store.chats.firstWhere((c) => c.name == name).id,
          '$name session $ago',
          at: DateTime(
            now.year,
            now.month,
            now.day - ago,
            hour + random.nextInt(4),
          ),
        );
      }
    }
    final binding = tester.binding;
    await binding.setSurfaceSize(const Size(390, 1250));
    addTearDown(() => binding.setSurfaceSize(null));
    await tap(find.byTooltip('Activity'));
    await until(find.text('Year'));
    expect(tester.takeException(), isNull);
    await shot('7-activity');

    // Filter to one log, then open a day from the calendar.
    await tap(find.widgetWithText(ChoiceChip, 'Gym'));
    await shot('8-activity-gym');
    await tap(find.widgetWithText(ChoiceChip, 'All'));
    final today = DateFormat('EEE d MMM y').format(now);
    await tap(find.byTooltip('$today\nGym'));
    await until(find.text(today));
    await shot('9-activity-day');
    await tap(
      find.descendant(
        of: find.byType(BottomSheet),
        matching: find.widgetWithText(ListTile, 'Gym'),
      ),
    );
    await until(find.byTooltip('Send'));
    await tap(find.byType(BackButton));

    // Quick log to an empty day, with and without a note.
    final emptyDay = find
        .byWidgetPredicate(
          (w) => w is Tooltip && (w.message ?? '').endsWith('\nNothing logged'),
        )
        .first;
    await until(emptyDay);
    final day = tester.widget<Tooltip>(emptyDay).message!.split('\n').first;
    Future<List<String>> logged() async => [
      for (final e in await store.entries())
        if (DateFormat('EEE d MMM y').format(e.at) == day)
          '${store.chat(e.chatId)!.name}: ${e.body}',
    ];
    await tap(emptyDay);
    await tester.enterText(
      find.widgetWithText(TextField, 'Note (optional)'),
      'Easy 5k',
    );
    await tester.pumpAndSettle();
    await shot('11-quick-log');
    await tap(find.byTooltip('Log Running'));
    await until(find.byTooltip('$day\nRunning'));
    expect(await logged(), ['Running: Easy 5k']);
    await shot('12-quick-logged');
    await tap(find.text('Undo'));
    await until(find.byTooltip('$day\nNothing logged'));
    expect(await logged(), isEmpty);
    await tap(find.byTooltip('$day\nNothing logged'));
    await tap(find.byTooltip('Log Gym'));
    await until(find.byTooltip('$day\nGym'));
    expect(await logged(), ['Gym: Done']);

    // Month view: tap a month's name, log to a day by its number, go back a
    // month with the arrow and forward with a swipe.
    final thisMonth = DateFormat('MMMM y').format(now);
    final lastMonth = DateTime(now.year, now.month - 1);
    await tap(find.text(DateFormat('MMM').format(lastMonth)));
    await until(find.text(DateFormat('MMMM y').format(lastMonth)));
    final before = (await store.entries()).length;
    await tap(find.text('15'));
    await until(
      find.text(
        DateFormat('EEE d MMM y')
            .format(DateTime(lastMonth.year, lastMonth.month, 15)),
      ),
    );
    await tap(find.byTooltip('Log Running'));
    await until(find.byType(BottomSheet), gone: true);
    expect(await store.entries(), hasLength(before + 1));
    expect(
      (await store.entries()).any(
        (e) =>
            e.body == 'Done' && e.at.month == lastMonth.month && e.at.day == 15,
      ),
      isTrue,
    );
    await tester.fling(find.text('15'), const Offset(-200, 0), 1000);
    await until(find.text(thisMonth));
    await shot('13-month');
    await tap(find.byTooltip('Previous month'));
    await until(find.text(thisMonth), gone: true);
    await tap(find.widgetWithText(TextButton, 'Year'));
    await tap(find.widgetWithText(TextButton, 'Month'));
    await until(find.text(thisMonth));
    await tap(find.widgetWithText(TextButton, 'Year'));
    await binding.setSurfaceSize(const Size(1100, 1250));
    await until(find.text('Year'));
    await shot('10-activity-wide');
    await store.close();
  });
}
