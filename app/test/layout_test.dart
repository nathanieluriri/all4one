import 'package:all4one/formats/html_doc.dart';
import 'package:all4one/reader/layout.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';

const look = PageLook(family: 'Reddit Sans', size: 18, line: 1.6, gap: 1, justify: false, text: Color(0xff000000), link: Color(0xff0000ff), quiet: Color(0xff888888));

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final words = List.generate(900, (i) => 'word$i').join(' ');
  final doc = parseHtmlSection('<h1>One</h1><p>$words</p><p style="text-indent:1.5em">Second one<sup>3</sup> with <i>slant</i>. $words</p><h2>Two</h2><p>End.</p>');

  test('pages cover every word once, in order, and fit', () async {
    for (final w in [280.0, 364.0, 620.0]) {
      final s = await laySection(doc, look, w, 500, const {});
      paginate(s, 600);
      expect(s.pages.length, greaterThan(3));
      var at = 0;
      for (final p in s.pages) {
        expect(p.start, inInclusiveRange(at, at + 1));
        expect(p.end, greaterThan(p.start));
        at = p.end;
        final last = p.slices.last;
        expect(last.y + s.heightOf(last), lessThanOrEqualTo(601));
      }
      expect(at, doc.blocks.last.end);
      for (var i = 0; i < s.pages.length; i++) {
        expect(s.pageOf(s.pages[i].start), i);
      }
    }
  });

  test('line offsets match where the text is drawn', () async {
    final s = await laySection(doc, look, 364, 500, const {});
    for (final l in s.laid.where((l) => l.lines.length > 2)) {
      for (final line in l.lines.skip(1)) {
        final box = l.boxes(line.start, line.start + 1).first;
        expect(box.top, closeTo(line.top, 1));
        expect(box.left, lessThan(2));
      }
    }
  });

  test('a place survives a change of text size', () async {
    final a = await laySection(doc, look, 364, 500, const {});
    paginate(a, 600);
    final at = a.pages[2].start;
    final b = await laySection(doc, const PageLook(family: 'Reddit Sans', size: 26, line: 1.4, gap: 1, justify: true, text: Color(0xff000000), link: Color(0xff0000ff), quiet: Color(0xff888888)), 300, 500, const {});
    paginate(b, 500);
    final p = b.pages[b.pageOf(at)];
    expect(at, inInclusiveRange(p.start, p.end));
  });
}
