import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

/// Android only; see MainActivity.kt.
const _storage = MethodChannel('log_chat/storage');

/// Takes precedence over the chosen folder, for scripts and trying things out.
String? get folderOverride {
  final dir = Platform.environment['LOG_CHAT_DIR'];
  return dir == null || dir.isEmpty ? null : p.absolute(dir);
}

/// iOS and macOS confine the app to its own folder.
bool get canChooseFolder => !Platform.isIOS && !Platform.isMacOS;

Future<File> _setting() async =>
    File(p.join((await getApplicationSupportDirectory()).path, 'folder.txt'));

/// Where the logs are. Only a folder the user didn't choose is created:
/// a chosen one that is missing may be on a drive that isn't there.
Future<String> logsFolder() async {
  final setting = await _setting();
  if (folderOverride == null && await setting.exists()) {
    return (await setting.readAsString()).trim();
  }
  final folder = folderOverride ?? await _defaultFolder();
  await Directory(folder).create(recursive: true);
  return folder;
}

Future<String> _defaultFolder() async {
  Directory base;
  try {
    base = await getApplicationDocumentsDirectory();
  } on MissingPlatformDirectoryException {
    base = await getApplicationSupportDirectory();
  }
  return p.join(base.path, 'log-chat');
}

Future<void> rememberFolder(String folder) async =>
    (await _setting()).writeAsString(folder);

/// A folder chosen by the user, or null if cancelled or not allowed.
Future<String?> pickFolder() async {
  if (!Platform.isAndroid) {
    final folder = await FilePicker.pickDirectory(dialogTitle: 'Logs folder');
    return folder?.toFilePath();
  }
  if (!await ensureStorageAccess()) return null;
  return _storage.invokeMethod<String>('pickFolder');
}

/// Whether [folder] may be read, as far as permissions go. Without this check
/// Android lists a shared folder as if it were empty.
Future<bool> hasAccessTo(String folder) async {
  if (!Platform.isAndroid) return true;
  final own = p.dirname((await getApplicationDocumentsDirectory()).path);
  return p.isWithin(own, folder) || await _hasStorageAccess();
}

Future<bool> _hasStorageAccess() async =>
    await _storage.invokeMethod<bool>('hasAccess') ?? false;

/// Asks for access to shared storage if needed. Android 11+ does that on a
/// settings page, so wait for the user to come back from it.
Future<bool> ensureStorageAccess() async {
  if (!Platform.isAndroid || await _hasStorageAccess()) return true;
  final back = Completer<void>();
  final listener = AppLifecycleListener(
    onResume: () {
      if (!back.isCompleted) back.complete();
    },
  );
  try {
    final granted = await _storage.invokeMethod<bool>('requestAccess');
    if (granted != null) return granted;
    await back.future;
  } finally {
    listener.dispose();
  }
  return _hasStorageAccess();
}
