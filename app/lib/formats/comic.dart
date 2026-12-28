import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:xml/xml.dart';

import 'book.dart';
import 'unpack.dart';
import 'zip.dart';

final _image = RegExp(r'\.(jpe?g|png|gif|webp|bmp)$', caseSensitive: false);

class ComicBook {
  ComicBook._(this._zip, this.pages, this.meta, this.rightToLeft);
  final ZipReader _zip;
  final List<String> pages;
  final BookMeta meta;
  final bool rightToLeft;

  static Future<ComicBook> open(String path) async {
    final zip = await ZipReader.open(path);
    final pages = zip.entries.keys.where((n) => _image.hasMatch(n) && !n.contains('__MACOSX') && !p.basename(n).startsWith('.')).toList()
      ..sort(naturalCompare);
    if (pages.isEmpty) {
      await zip.close();
      throw const FormatException('There are no pictures in this comic');
    }
    final meta = BookMeta();
    var rtl = false;
    final info = zip.entries.keys.where((n) => p.basename(n).toLowerCase() == 'comicinfo.xml').firstOrNull;
    if (info != null) {
      try {
        final root = XmlDocument.parse((await zip.text(info))!).rootElement;
        String? at(String n) {
          final t = root.childElements.where((e) => e.name.local == n).firstOrNull?.innerText.trim();
          return t == null || t.isEmpty ? null : t;
        }

        final series = at('Series'), number = at('Number'), title = at('Title');
        meta
          ..series = series
          ..seriesNo = double.tryParse(number ?? '')
          ..title = title ?? (series == null ? null : [series, ?number].join(' '))
          ..author = at('Writer') ?? at('Penciller')
          ..year = int.tryParse(at('Year') ?? '')
          ..language = at('LanguageISO')
          ..description = at('Summary')
          ..subjects = at('Genre')?.split(',').map((s) => s.trim()).toList() ?? [];
        rtl = at('Manga') == 'YesAndRightToLeft';
      } on XmlException {
        // A broken ComicInfo only costs the details, not the comic.
      }
    }
    return ComicBook._(zip, pages, meta, rtl);
  }

  Future<Uint8List> page(int i) async => (await _zip.read(pages[i]))!;
  Future<void> close() => _zip.close();
}

/// Comics are kept as plain zips, so every page opens on its own. RAR, 7z and
/// tar files and folders of pictures are repacked once, on import.
Future<void> repackComic(String source, String target) async {
  final work = Directory('$target.parts');
  try {
    final names = await unpackArchive(source, work.path);
    if (!names.any(_image.hasMatch)) throw const FormatException('There are no pictures in this comic');
    final out = ZipStoreWriter(target);
    for (var i = 0; i < names.length; i++) {
      out.add(names[i].replaceAll('\\', '/'), await File('${work.path}/$i').readAsBytes());
    }
    out.close();
  } finally {
    if (work.existsSync()) await work.delete(recursive: true);
  }
}

Future<void> packFolder(List<String> files, String target) async {
  final out = ZipStoreWriter(target);
  for (final f in files) {
    out.add(p.basename(f), await File(f).readAsBytes());
  }
  out.close();
}

bool isPicture(String path) => _image.hasMatch(path);
