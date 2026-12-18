import 'dart:io';

import 'package:flutter/material.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart' as mobile;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'home_screen.dart';
import 'store.dart';
import 'theme.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final DatabaseFactory factory;
  if (Platform.isAndroid || Platform.isIOS) {
    factory = mobile.databaseFactory;
  } else {
    sqfliteFfiInit();
    factory = databaseFactoryFfi;
  }
  final dir = await getApplicationSupportDirectory();
  final store = await LogStore.open(factory, p.join(dir.path, 'log_chat.db'));
  runApp(LogChatApp(store: store));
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
