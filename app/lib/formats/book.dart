import 'dart:typed_data';

import '../data/lang.dart';

/// Why a file can't be opened, in words for the reader.
class BadFile extends FormatException {
  const BadFile(super.message);

  /// The reader hears that it is damaged, and the log [how].
  BadFile.damaged(String how) : super(t('import.damaged'), how);
}

class LockedFile implements Exception {
  const LockedFile();
  @override
  String toString() => t('import.locked');
}

class BookMeta {
  String? title, author, language, description, series;
  double? seriesNo;
  int? year;
  List<String> subjects = [];
}

class RawSection {
  RawSection(this.id, this.html, {this.css = '', this.title});
  final String id;
  final Future<String> Function() html;
  final String css;
  String? title;
}

class TocEntry {
  TocEntry(this.title, this.section, {this.anchor, this.depth = 0});
  final String title;
  final int section;
  final String? anchor;
  final int depth;
}

/// What every reflowable format is turned into before it reaches the reader.
abstract class RawBook {
  BookMeta get meta;
  List<RawSection> get sections;
  List<TocEntry> get toc;
  Future<Uint8List?> cover();
  Future<Uint8List?> resource(String href);

  /// Maps an internal link to a section and an anchor inside it.
  (int, String?)? resolve(String fromSection, String href);
  Future<void> close() async {}
}

enum BlockKind { text, heading, image, rule, pre }

abstract final class Mark {
  static const bold = 1, italic = 2, underline = 4, strike = 8, sup = 16, sub = 32, mono = 64, smallCaps = 128;
}

class Span {
  Span(this.start, this.end, this.marks, this.scale, this.href);
  final int start, end, marks;
  final double scale;
  final String? href;
}

/// Where a run of text came from in the source document, for writing CFIs.
class Origin {
  const Origin(this.at, this.path, this.offset);
  final int at;
  final String path;
  final int offset;
}

class Block {
  Block(this.kind);
  BlockKind kind;
  int start = 0;
  String text = '';
  List<Span> spans = [];
  int level = 0;
  double indent = 0, left = 0, right = 0, before = 0, after = 0;
  String? align;
  String? marker;
  String? image;
  bool pageBreak = false;
  List<(int, String)> anchors = [];
  List<Origin> origins = [];

  /// An image still takes one position, so a place can point at it.
  int get length => kind == BlockKind.image || kind == BlockKind.rule ? 1 : text.length;
  int get end => start + length;
}

class SectionDoc {
  SectionDoc(this.blocks) {
    var at = 0;
    for (final b in blocks) {
      b.start = at;
      at += b.length + 1;
    }
    length = at;
  }
  final List<Block> blocks;
  late final int length;

  Block? blockAt(int offset) {
    Block? hit;
    for (final b in blocks) {
      if (b.start > offset) break;
      hit = b;
    }
    return hit;
  }

  int? anchor(String id) {
    for (final b in blocks) {
      for (final (at, name) in b.anchors) {
        if (name == id) return b.start + at;
      }
    }
    return null;
  }

  String textBetween(int from, int to) {
    final out = StringBuffer();
    for (final b in blocks) {
      if (b.end <= from || b.start >= to || b.text.isEmpty) continue;
      if (out.isNotEmpty) out.write('\n');
      out.write(b.text.substring((from - b.start).clamp(0, b.text.length), (to - b.start).clamp(0, b.text.length)));
    }
    return out.toString();
  }

  String? cfi(int sectionIndex, int offset) {
    final b = blockAt(offset);
    if (b == null || b.origins.isEmpty) return null;
    var o = b.origins.first;
    for (final x in b.origins) {
      if (b.start + x.at > offset) break;
      o = x;
    }
    return 'epubcfi(/6/${(sectionIndex + 1) * 2}!${o.path}:${o.offset + (offset - b.start - o.at)})';
  }

  int? offsetOfCfi(String cfi) {
    final m = RegExp(r'!([^:)]+):(\d+)\)$').firstMatch(cfi);
    if (m == null) return null;
    final path = m[1]!, at = int.parse(m[2]!);
    int? hit;
    for (final b in blocks) {
      for (final o in b.origins) {
        if (o.path == path && o.offset <= at) hit = b.start + o.at + at - o.offset;
      }
    }
    return hit;
  }
}
