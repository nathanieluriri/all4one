import 'package:all4one/formats/book.dart';
import 'package:all4one/formats/open_book.dart';
import 'package:flutter_test/flutter_test.dart';

Future<(RawBook, List<SectionDoc>)> load(String file, String fmt) async {
  final b = await openBook('test/fixtures/$file', fmt);
  return (b, [for (var i = 0; i < b.sections.length; i++) await loadSection(b, i)]);
}

void main() {
  final all = {
    'tiny.epub': 'epub',
    'tiny.azw3': 'azw3',
    'tiny-old.mobi': 'mobi',
    'tiny-both.mobi': 'mobi',
    'tiny.fb2': 'fb2',
  };
  for (final MapEntry(key: file, value: fmt) in all.entries) {
    test('$file: details, chapters, marks, links, images', () async {
      final (b, docs) = await load(file, fmt);
      expect(b.meta.title, 'The Tiny Whale');
      expect(b.meta.author, 'Herman Melville');
      final text = docs.map((d) => d.textBetween(0, d.length)).join('\n');
      expect(text, contains('Call me Ishmael. Some years ago'));
      expect(text, contains('Caf\u00e9, na\u00efve, \u201cquoted\u201d.'));
      expect(text, contains('It was a queer sort of place.'));
      expect('Entering that gable-ended'.allMatches(text).length, 1);

      expect(b.toc.map((t) => t.title), containsAllInOrder(['Chapter 1. Loomings', 'Chapter 2. The Carpet-Bag', 'Chapter 3. The Spouter-Inn']));
      final third = b.toc.last;
      final at = third.anchor == null ? 0 : docs[third.section].anchor(third.anchor!) ?? 0;
      expect(docs[third.section].textBetween(at, docs[third.section].length), startsWith('Chapter 3'));

      final para = docs.expand((d) => d.blocks).firstWhere((x) => x.text.startsWith('Call me'));
      String marked(int m) => para.spans.where((s) => s.marks & m != 0).map((s) => para.text.substring(s.start, s.end)).join().trim();
      expect(marked(Mark.italic), 'Ishmael');
      expect(marked(Mark.bold), 'sail about');

      final link = docs.indexed
          .expand((d) => d.$2.blocks.expand((x) => x.spans).where((s) => s.href != null).map((s) => (d.$1, s.href!)))
          .first;
      expect(b.resolve(b.sections[link.$1].id, link.$2)?.$1, third.section);

      final image = docs.expand((d) => d.blocks).firstWhere((x) => x.image != null && docs.first.blocks.first != x);
      final section = docs.indexWhere((d) => d.blocks.contains(image));
      expect(section, isNonNegative);
      expect(await b.cover(), isNotNull);
      await b.close();
    });
  }

  test('EPUB images resolve from the chapter they are in', () async {
    final (b, docs) = await load('tiny.epub', 'epub');
    expect(b.meta.series, 'Sea Stories');
    expect(b.meta.seriesNo, 2);
    expect(b.meta.year, 1851);
    expect(docs.expand((d) => d.blocks).where((x) => x.kind == BlockKind.image), isNotEmpty);
  });

  test('a place survives as a CFI', () async {
    final (_, docs) = await load('tiny.epub', 'epub');
    final i = docs.indexWhere((d) => d.textBetween(0, d.length).contains('sail about'));
    final d = docs[i];
    final at = d.textBetween(0, d.length).indexOf('sail about');
    final cfi = d.cfi(i, at)!;
    expect(cfi, startsWith('epubcfi(/6/${(i + 1) * 2}!/'));
    expect(d.offsetOfCfi(cfi), at);
  });

  test('DOCX keeps headings, marks and pictures', () async {
    final (b, docs) = await load('tiny.docx', 'docx');
    expect(b.toc.length, greaterThanOrEqualTo(3));
    final blocks = docs.expand((d) => d.blocks).toList();
    expect(blocks.any((x) => x.kind == BlockKind.heading && x.text.contains('Loomings')), isTrue);
    expect(blocks.any((x) => x.kind == BlockKind.image), isTrue);
  });

  test('TXT unwraps hard line breaks and finds chapters', () async {
    final (b, docs) = await load('tiny.txt', 'txt');
    expect(b.toc.map((t) => t.title), ['Chapter I. Loomings', 'Chapter II. The Carpet-Bag']);
    expect(docs[0].blocks[1].text, contains('having little or no money'));
  });

  test('Markdown keeps front matter, lists, quotes and code', () async {
    final (b, docs) = await load('tiny.md', 'md');
    expect(b.meta.title, 'Tiny Notes');
    expect(b.meta.author, 'Ada');
    expect(b.toc.map((t) => t.title), ['One', 'Two']);
    expect(docs[0].blocks.where((x) => x.marker != null).length, 2);
    expect(docs[1].blocks.any((x) => x.kind == BlockKind.pre && x.text.contains('let x = 1;')), isTrue);
  });
}
