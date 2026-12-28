import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as fs;
import 'package:flutter/services.dart';

import '../data/models.dart';

/// Picking, saving and receiving files. Android goes through a small channel in
/// MainActivity; Windows and Linux use the system dialogs.
abstract final class Files {
  static const _channel = MethodChannel('all4one/files');
  static final _incoming = StreamController<List<String>>.broadcast();

  /// Files another app opened or shared with this one.
  static Stream<List<String>> get incoming => _incoming.stream;

  /// Picked files on Android are already private copies.
  static bool get copies => Platform.isAndroid;

  static Future<List<String>> listen() async {
    if (!Platform.isAndroid) return const [];
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'incoming') _incoming.add((call.arguments as List).cast());
    });
    return (await _channel.invokeListMethod<String>('initial')) ?? const [];
  }

  static Future<List<String>> pickBooks({bool audio = true, bool text = true}) async {
    if (Platform.isAndroid) return (await _channel.invokeListMethod<String>('pick')) ?? const [];
    final ends = [
      for (final e in fileKinds.entries)
        if (e.value == Kind.audio ? audio : text) e.key,
    ];
    final all = await fs.openFiles(
      acceptedTypeGroups: [
        fs.XTypeGroup(label: 'Books, comics and audio', extensions: ends),
        if (Platform.isLinux || Platform.isWindows) const fs.XTypeGroup(label: 'All files'),
      ],
    );
    return [for (final f in all) f.path];
  }

  static Future<String?> pickPicture() async {
    if (Platform.isAndroid) return (await _channel.invokeListMethod<String>('pick', {'type': 'image/*', 'one': true}))?.firstOrNull;
    return (await fs.openFile(
      acceptedTypeGroups: [
        const fs.XTypeGroup(label: 'Pictures', extensions: ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp']),
      ],
    ))?.path;
  }

  static Future<String?> pickFolder({String? button}) async =>
      Platform.isAndroid ? _channel.invokeMethod<String>('folder') : fs.getDirectoryPath(confirmButtonText: button);

  static Future<bool> saveText(String name, String mime, String text) => saveBytes(name, mime, utf8.encode(text));

  static Future<bool> saveBytes(String name, String mime, Uint8List bytes) async {
    if (Platform.isAndroid) return await _channel.invokeMethod<bool>('save', {'name': name, 'mime': mime, 'bytes': bytes}) ?? false;
    final to = await fs.getSaveLocation(suggestedName: name);
    if (to == null) return false;
    await File(to.path).writeAsBytes(bytes);
    return true;
  }

  // A folder the user picks for sync. Android only hands out a link to it.

  static Future<String?> pickSyncFolder() async =>
      Platform.isAndroid ? _channel.invokeMethod<String>('syncFolder') : fs.getDirectoryPath(confirmButtonText: 'Sync here');

  static Future<Map<String, String>> readSync(String folder) async {
    if (Platform.isAndroid) return (await _channel.invokeMapMethod<String, String>('readSync', {'folder': folder})) ?? const {};
    final dir = Directory(folder);
    if (!dir.existsSync()) throw FileSystemException('The folder is gone', folder);
    return {
      for (final f in dir.listSync().whereType<File>())
        if (f.path.endsWith('.all4one.json')) f.uri.pathSegments.last: await f.readAsString(),
    };
  }

  static Future<void> writeSync(String folder, String name, String text) async {
    if (Platform.isAndroid) {
      await _channel.invokeMethod<void>('writeSync', {'folder': folder, 'name': name, 'text': text});
      return;
    }
    final to = '$folder${Platform.pathSeparator}$name';
    await File('$to.tmp').writeAsString(text, flush: true);
    await File('$to.tmp').rename(to);
  }

  static Future<bool> get lowMemory async {
    if (Platform.isAndroid) return await _channel.invokeMethod<bool>('slow') ?? false;
    return Platform.numberOfProcessors < 4;
  }
}
