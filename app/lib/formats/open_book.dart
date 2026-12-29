import 'dart:io';
import 'dart:typed_data';

import 'package:path/path.dart' as p;

import '../data/lang.dart';
import 'book.dart';
import 'epub.dart';
import 'html_doc.dart';
import 'mobi.dart';
import 'simple_books.dart';

Future<RawBook> openBook(String path, String fmt) async {
  final name = p.basenameWithoutExtension(path);
  Future<Uint8List> bytes() => File(path).readAsBytes();
  switch (fmt) {
    case 'epub':
      return EpubBook.open(path);
    case 'mobi' || 'azw3' || 'azw' || 'prc':
      final b = MobiBook.parse(await bytes());
      await b.finish();
      return b;
    case 'fb2':
      return parseFb2(await bytes());
    case 'docx':
      return parseDocx(await bytes(), name);
    case 'md':
      return parseMarkdown(await bytes(), name);
    case 'txt':
      return parseTxt(await bytes(), name);
  }
  throw BadFile(t('import.unsupported', {'format': fmt.toUpperCase()}));
}

Future<SectionDoc> loadSection(RawBook book, int index) async {
  final s = book.sections[index];
  return parseHtmlSection(await s.html(), css: s.css);
}
