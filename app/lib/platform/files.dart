import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:file_selector/file_selector.dart' as fs;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../data/lang.dart';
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
        fs.XTypeGroup(label: t('import.pick.books'), extensions: ends),
        if (Platform.isLinux || Platform.isWindows) fs.XTypeGroup(label: t('import.pick.all')),
      ],
    );
    return [for (final f in all) f.path];
  }

  static Future<String?> pickPicture() async {
    if (Platform.isAndroid) return (await _channel.invokeListMethod<String>('pick', {'type': 'image/*', 'one': true}))?.firstOrNull;
    return (await fs.openFile(
      acceptedTypeGroups: [
        fs.XTypeGroup(label: t('import.pick.pictures'), extensions: const ['jpg', 'jpeg', 'png', 'webp', 'gif', 'bmp']),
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

  /// The name of a file made of a title.
  static String nameOf(String title, String end) {
    final name = title.replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1f]'), ' ').replaceAll(RegExp(r'\s+'), ' ').replaceAll(RegExp(r'^[. ]+|[. ]+$'), '');
    return '${name.isEmpty ? 'one4all' : name.length > 120 ? name.substring(0, 120).trim() : name}.$end';
  }

  /// Puts a copy of [from] where the reader and other apps can find it. Gives the folder to tell, an empty one when the
  /// reader chose the place themselves, and null when they thought better of it.
  static Future<String?> keep(String from, String name, {bool audio = false}) async {
    if (Platform.isAndroid) return _channel.invokeMethod<String>('keep', {'path': from, 'name': name, 'audio': audio});
    final dir = Directory(p.join((await getApplicationDocumentsDirectory()).path, 'one4all'));
    await dir.create(recursive: true);
    final plain = p.basenameWithoutExtension(name), end = p.extension(name);
    var to = p.join(dir.path, name);
    for (var n = 2; File(to).existsSync(); n++) {
      to = p.join(dir.path, '$plain ($n)$end');
    }
    final half = File('$to.part');
    try {
      await File(from).copy(half.path);
      await half.rename(to);
    } on Object {
      if (half.existsSync()) half.deleteSync();
      rethrow;
    }
    return dir.path;
  }

  // A folder the user picks for sync. Android only hands out a link to it.

  static Future<String?> pickSyncFolder() async =>
      Platform.isAndroid ? _channel.invokeMethod<String>('syncFolder') : fs.getDirectoryPath(confirmButtonText: t('sync.here'));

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
}
