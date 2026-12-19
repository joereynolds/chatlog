import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as mobile;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'folder.dart';
import 'home_screen.dart';
import 'migrate.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final store = await LogStore.open(await logsFolder(), hasAccess: hasAccessTo);
  if (store.error == null && folderOverride == null) await _migrate(store);
  // Not everything that changes the files can be noticed as it happens.
  AppLifecycleListener(onResume: store.reload);
  runApp(LogChatApp(store: store));
}

Future<void> _migrate(LogStore store) async {
  final DatabaseFactory factory;
  if (Platform.isAndroid || Platform.isIOS) {
    factory = mobile.databaseFactory;
  } else {
    sqfliteFfiInit();
    factory = databaseFactoryFfi;
  }
  final dir = await getApplicationSupportDirectory();
  try {
    await migrateDatabase(factory, p.join(dir.path, 'log_chat.db'), store);
  } catch (error, stack) {
    // The database is still there, so this is tried again next time.
    debugPrint('Migration failed: $error\n$stack');
  }
}

class LogChatApp extends StatelessWidget {
  const LogChatApp({super.key, required this.store});

  final LogStore store;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Log Chat',
      debugShowCheckedModeBanner: false,
      theme: appTheme,
      home: HomeScreen(store: store),
    );
  }
}
